# Độ phủ mã và tự cài lỗi (bước 7)

Sản phẩm bước 7 của `apb-uart-sinh-vien/HD-testplan-testbench.html`:
- Bảng lỗi cài thử, gồm mục đặc tả, mô tả lỗi và test phát hiện đầu tiên.
- Độ phủ ≥ 95 %, hoặc giải thích từng dòng chưa phủ.

Mọi lần chạy dùng Questa Altera Starter FPGA Edition 2025.2, RTL hiện tại trong `rtl/`, ngày 17/12/2026.

## 1. Độ phủ mã (D1)

`D1 = 6 × min(cov, 95 %) / 95 %`, trong đó cov là trung bình độ phủ statement, branch và FSM state.

### 1.1 Lõi `apb_uart`, suite `doi`

Lệnh: `make regress SUITE=doi FILES_F=files_doi.f SEEDS="1 7 2026" COV=1`, sau đó `make cov`. Kết quả PASS 117/117. Bảng dưới gộp 117 file `cov.ucdb`. Bản đầy đủ ở `docs/results/cov_summary_doi.txt`.

| Module | Statement | Branch | FSM state |
|---|---|---|---|
| `apb_slave` | 100 % | 100 % | - |
| `sync2` | 100 % | 100 % | - |
| `uart_baud_gen` | 100 % (20/20) | 100 % (15/15) | - |
| `uart_regs` | 100 % (95/95) | 100 % (65/65) | - |
| `uart_rx_ctrl` | 100 % (30/30) | 100 % (26/26) | 100 % (6/6) |
| `uart_rx_dp` | 100 % (61/61) | 100 % (46/46) | - |
| `uart_tx_ctrl` | 100 % (28/28) | 100 % (29/29) | 100 % (7/7) |
| `uart_tx_dp` | 100 % (34/34) | 100 % (27/27) | - |

Mọi module đạt 100 %, vượt mốc 95 %, nên D1 đạt tối đa (6/6) và không có dòng chưa phủ nào cần giải thích.

Có hai điểm cần biết:
- **Nhánh `default` của FSM:** hai FSM trong `uart_tx_ctrl.v` và `uart_rx_ctrl.v` bọc nhánh này bằng `// coverage off` … `// coverage on`. Nhánh này không bao giờ tới được, vì mọi mã trạng thái 3 bit chưa dùng đều không có đường vào. Vì vậy nó không được tính vào số liệu.
- **Bộ `public`:** riêng 20 test P × 3 seed cũng đạt 100 % ở mọi module. Kết quả này cho thấy độ phủ dòng không đủ để đánh giá chất lượng testbench, và đó là lý do cần phần cài lỗi ở mục 2.

### 1.2 Cầu SPI và wrapper, suite `spi`

Lệnh: `make regress SUITE=spi FILES_F=files_spi.f TOP=tb_tt_top RTL="<16 tệp rtl/*.v>" SEEDS="1 7 2026" COV=1 RUNTAG=_cov`, sau đó gộp 75 file `cov.ucdb` bằng `vcover merge`. Kết quả PASS 75/75. Bản đầy đủ ở `docs/results/cov_summary_spi.txt`.

| Module | Statement | Branch | FSM state |
|---|---|---|---|
| `spi2apb_ctrl` | 100 % (11/11) | - | - |
| `spi2apb_dp` | 100 % (56/56) | 100 % (40/40) | - |
| `tt_um_hust_apb_uart` | 100 % (2/2) | - | - |

`spi2apb_ctrl` chỉ gồm lệnh `assign`. Pha khung được suy ra từ `bit_cnt`, còn trạng thái APB là cặp `{psel, penable}` trong datapath. Vì vậy module này không có branch, và Questa không nhận ra FSM nào trong đó để đo FSM state.

Suite `spi` cũng chạy qua lõi UART, nhưng chỉ ở mức cần để kiểm cầu SPI. Ví dụ `uart_rx_ctrl` chỉ đạt 86,66 % statement, `uart_tx_ctrl` 89,28 %, vì các test SPI không đi qua một số nhánh của bộ thu và bộ phát. Những dòng này đã được suite `doi` phủ đủ ở mục 1.1, nên tính chung cả hai suite, **mọi module RTL của đội đều đạt 100 % statement, branch và FSM state**.

### 1.3 Covergroup chức năng

Bản Starter không có license `svverification`, nên các covergroup trong `coverage.sv` được thay bằng bộ đếm thường (`+define+NO_COVERGROUP`) và không đo được. Muốn có số liệu covergroup thì phải chạy trên Questa bản đầy đủ.

## 2. Tự cài lỗi (chuẩn bị cho D2)

Ban tổ chức chấm D2 bằng cách chạy testbench của đội trên 10 bản RTL tham chiếu, mỗi bản có một lỗi. Để kiểm tra trước, mình tạo các bản sao của `rtl/`, mỗi bản sửa đúng một dòng ở một mục đặc tả. RTL thật không đổi. Các bản lỗi được lưu ở `apb-uart-sinh-vien/public-tests/run_step7_doi/mutants/m*/`. Thư mục này nằm trong `.gitignore`, nên chỉ có trên máy đã chạy.

### 2.1 Mười lỗi ở tám mục đặc tả mà file hướng dẫn khuyên kiểm

Mỗi bản lỗi chạy suite `doi` và suite `public` với seed 1 và `STOP_ON_FAIL=1`. Cột "Test phát hiện đầu tiên" là test đầu tiên FAIL theo thứ tự trong `suites/<suite>.txt`.

| # | Mục | Lỗi cài (tệp: dòng gốc → dòng lỗi) | Test phát hiện đầu tiên (`doi`) | Thông báo | `public` |
|---|---|---|---|---|---|
| m1 | 4 (CFG) | `uart_regs.v`: `cfg <= wdata[6:0]` → `cfg <= {1'b0, wdata[5:0]}` (mất `rx_dis`) | D1.01 | STAT đọc `0x01`, kỳ vọng `0x21` | P1.3 |
| m2 | 4.5 | `uart_regs.v`: đọc RXDATA không xoá `parity_err` | D4.10 | `5O1 sai parity: STAT=0x05 còn cờ sau khi đọc RXDATA` | P4.3 |
| m3 | 5.1 | `uart_regs.v`: `BAUD[15:8]` ghi theo `strb[0]` thay vì `strb[1]` | D1.01 | đọc 0x014 sai giá trị | P1.3 |
| m4 | 5.2 E2 | `uart_regs.v`: `e2 = wr_en & (sel_rx \| sel_stat)` → `wr_en & sel_rx` | D1.01 | `pslverr = 0, kỳ vọng 1 (ghi 0x010 …)` | **không bắt** |
| m5 | 6.1 | `uart_tx_dp.v`: `par ^ ~parity_type` → `par ^ parity_type` | D3.01 | `2400 baud 5O1 #0 0x55: bit parity sai` | P3.1 |
| m6 | 6.2 | `uart_rx_ctrl.v`: chỉ lấy mẫu stop bit ở `S_STOP1` (bỏ kiểm stop 2) | D4.10 | `5N2 stop 2 = 0: frame_err = 0, kỳ vọng 1` | P4.4 |
| m7 | 6.2 | `uart_rx_dp.v`: `^ ~parity_type` → `^ parity_type` khi tính `perr` | D2.03 | `D2.03 không cờ lỗi` | P4.1 |
| m8 | 6.4 | `uart_regs.v`: `rts_n = rts_n_q \| rx_dis \| rx_done` → bỏ `rx_dis` | D1.01 | `SVA ap_rts_eq vi phạm` | P2.1 |
| m9 | 7 | `uart_regs.v`: `err_ie` không tính `overrun` | D6.01 | `irq = 1 khi overrun (err_ie)` | **không bắt** |
| m12 | 4.3 | `uart_baud_gen.v`: `acc <= sum[3:0]` → `acc <= div_frac` (bộ tích luỹ phần lẻ không cộng dồn) | D1.03 | `khung TX sau reset: độ rộng bit trung bình 8960.0 ns, danh định 8680.6 ns, lệch 3.22 %` | P3.1 |

m1–m9 được làm trước. Khi rà lại thì thấy mục 4.3 (bộ chia baud) chưa có lỗi nào, vì m1 nằm ở thanh ghi CFG của mục 4. Lỗi m12 được thêm sau để phủ mục này.

Bộ `doi` bắt được 10/10 lỗi, bộ `public` bắt được 8/10. Hai lỗi bộ `public` bỏ sót là E2 khi ghi STAT và ngắt `err_ie` khi có overrun. Bộ `doi` bắt được cả hai nhờ D1.01 (ghi ngẫu nhiên vào mọi địa chỉ) và D6.01 (kiểm từng nguồn của `err_ie`).

Tóm tắt từng lần chạy ở `apb-uart-sinh-vien/public-tests/run_step7_doi/mutants/run_regress_*_doi.csv`, riêng m12 ở `m12_doi.csv` và `m12_public.csv`.

### 2.2 Ba lỗi dùng để kiểm assertion của đội

D1.01 được chạy với `TOP="tb_top doi_top"`, tức có gắn `doi_checker` (xem `docs/assertions.md`):

| # | Mục | Lỗi cài | Assertion bắt |
|---|---|---|---|
| m4 | 5.2 E2 | như trên | `ap_e2_write_ro` (cùng lúc với kiểm tra của RegModel) |
| m10 | 7 | `uart_regs.v`: `irq_q <= (ier[0] & tx_done) \| …` → `irq_q <= tx_done \| …` | `ap_irq_off`, ngay sau reset |
| m11 | 4 | `uart_regs.v`: CFG đọc `{24'd0, 1'b1, cfg}` (bit 7 rfu bằng 1) | `ap_rfu_read_zero` |

### 2.3 Mười hai lỗi M1–M12 đội đã cài trước đó

Mục 7 của `docs/testplan.md` ghi 12 lỗi khác, gồm cả cầu SPI. Mỗi lỗi được kiểm bằng test nhắm riêng vào nó. Hai bộ lỗi không trùng nhau. Tổng cộng có 24 lỗi cài thử (m1–m12 và M1–M12), và lỗi nào cũng bị ít nhất một test hoặc assertion của đội bắt.

M1–M12 ban đầu được chạy trên Questa 10.7c, nhưng các bản RTL lỗi không được giữ lại. Ngày 17/12/2026, chúng được dựng lại theo mô tả trong testplan và chạy lại trên Questa Starter 2025.2, seed 1. Mỗi bản sửa một dòng, riêng M11 sửa hai dòng vì phải đổi cả hai trạng thái stop. Cả 22 lần chạy test đích đều FAIL đúng chỗ như testplan ghi. Dữ liệu ở `docs/results/mutants_M1-M12_starter.csv`.

| # | Lỗi cài (tệp: dòng gốc → dòng lỗi) | Test đích: thông báo đầu tiên |
|---|---|---|
| M1 | `spi2apb.v`: `spi_miso = miso_q & ~spi_cs_n` → `spi_miso = miso_q` | SPI-14, SPI-11: `SVA ap_miso_idle_at_cs_rise vi phạm` |
| M2 | `spi2apb_ctrl.v`: `req_wr` ở `at_47` → `bit_cnt == 46` | SPI-08: lệnh ghi huỷ sau 48 sườn không có tác dụng; SPI-09: huỷ sau 47 bit đã có tác dụng |
| M3 | `spi2apb_ctrl.v`: `req_wr` bỏ `& ~cmd_err` | SPI-05: lệnh ghi IER có cmd_err đã có tác dụng; SPI-25: MISO sai bit 55 |
| M4 | `uart_regs.v`: `addr_ok` bỏ `addr[1:0] == 0` | ERR-03: `pslverr = 0, kỳ vọng 1 (đọc 0x005)` |
| M5 | `uart_baud_gen.v`: `carry = sum[4]` → `carry = 1'b0` | TX-05: bit 0 dài 10 416 chu kỳ, đặc tả 10 417; RST-07: 640 thay vì 651 |
| M6 | `uart_regs.v`: E3 của CTRL bỏ `& ~ctrl_srst` | ERR-07, RST-06: `pslverr = 1, kỳ vọng 0 (ghi 0x00c)` |
| M7 | `uart_regs.v`: E4 thêm `\| rx_done` | ERR-10: `pslverr = 1, kỳ vọng 0 (ghi 0x008)` |
| M8 | `uart_regs.v`: `rx_new = rx_valid & ~(rx_done & ~rd_rx)` → `rx_valid & ~rx_done` | RX-09: khung hai bị mất mà không có overrun |
| M9 | `spi2apb_ctrl.v`: `rise_ok` bỏ `& ~ph_done` | SPI-20: bit thừa sau bit 56 đã tạo lệnh đọc RXDATA |
| M10 | `uart_regs.v`: `addr_ok` bỏ `idx != 7` | P2.1, D2.01: `pslverr = 0, kỳ vọng 1` tại 0x01C; SPI-04: MISO sai bit 55 |
| M11 | `uart_rx_ctrl.v`: stop bit cuối về IDLE ở `bit_end` thay vì `samp` (2 dòng) | RX-20 (δ = +2 %), RX-02, D4.04: khung sau đọc sai |
| M12 | `uart_tx_dp.v`: `dp_start` không xoá `tick_cnt` | TX-20: sườn ở 638 chu kỳ, không phải bội số của L = 217; TX-05: bit 0 dài 9 766 chu kỳ |

Các bản RTL M1–M12 được lưu ở `apb-uart-sinh-vien/public-tests/run_step7_doi/mutants/M1-M12/`. Vì Windows không phân biệt chữ hoa và chữ thường trong tên thư mục, chúng không thể nằm cạnh `m1`–`m12`.
