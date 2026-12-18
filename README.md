# APB UART với cầu SPI → APB

Khối UART giao tiếp qua bus APB4, viết bằng Verilog theo đặc tả APB-UART 1.2 (ET4030). Kèm theo là một cầu SPI → APB để điều khiển UART từ bên ngoài chip, và một wrapper cho Tiny Tapeout.

## Tính năng

- Giao tiếp slave APB4, không có wait state, báo lỗi `pslverr` cho 5 trường hợp (E1–E5)
- Khung truyền: 5–8 bit dữ liệu, 1 hoặc 2 stop bit, parity chẵn/lẻ/không
- Bộ chia baud phân số `D = div_int + div_frac/16`, lấy mẫu 16 lần mỗi bit
- Bộ thu lấy mẫu giữa bit, phát hiện lỗi parity, lỗi khung và overrun
- Bắt tay phần cứng `cts_n` / `rts_n`
- Ngắt `irq` có thể bật riêng cho TX xong, RX xong và lỗi
- Soft reset qua thanh ghi CTRL
- Một clock duy nhất (`pclk`), reset `presetn` không đồng bộ cho mọi flip-flop, mọi khối con dùng xung cho phép `tick`

## Sơ đồ khối

```
                         tt_um_hust_apb_uart
 ┌──────────────────────────────────────────────────────────────────────┐
 │ spi2apb                          apb_uart_core                       │
 │ ┌──────────────────┐   APB4    ┌────────────────────────────────────┐│
 │ │ sync2 ×3         │──────────▶│ apb_slave ──▶ uart_regs            ││
 │ │ spi2apb_ctrl     │◀──────────│ (tổ hợp)  ◀── (thanh ghi, E1–E5,   ││
 │ │ spi2apb_dp       │           │               cờ, irq, rts_n)      ││
 │ └──────────────────┘           │     │ cfg, tx_data, start, srst    ││
 │  ▲   ▲    ▲     │              │     ▼                              ││
 │  cs sclk mosi  miso            │ uart_baud_gen ──tick──┬──────┐     ││
 │                                │                       ▼      ▼     ││
 │                                │ uart_tx (ctrl + dp)  uart_rx (ctrl ││
 │                                │       │                 + dp) ▲    ││
 │                                │       │   sync2 ──cts_s       │    ││
 │                                │       │   sync2 ──rx_s ───────┘    ││
 │                                └───────│──────▲──────▲─────────────┘│
 └────────────────────────────────────────│──────│──────│──────────────┘
                                          tx   cts_n    rx
```

`apb_uart` là module có tên và cổng đúng theo đặc tả (mục 2). Nó chỉ bọc `apb_uart_core` và bỏ đi các cổng trạng thái phụ dùng cho wrapper TT.

Lõi phát, lõi thu và `spi2apb` viết theo FSMD: controller (FSM) phát các lệnh `dp_*` rộng 1 chu kỳ, datapath chứa bộ đếm và thanh ghi, chỉ đổi khi có lệnh. Bộ đồng bộ `sync2` đặt riêng ở biên vào, không thuộc datapath.

| Controller | Trạng thái |
|------------|------------|
| `uart_tx_ctrl` | IDLE → WAIT (chờ `cts_n` = 0) → START → DATA → [PAR] → STOP1 → [STOP2] → IDLE |
| `uart_rx_ctrl` | IDLE → START (kiểm tra lại ở tick 8) → DATA → [PAR] → STOP1 → [STOP2] → IDLE; về IDLE ngay sau khi lấy mẫu stop bit cuối |
| `spi2apb_ctrl` | Khung SPI: CMD → PAD → DATA → STAT → DONE, suy ra từ `bit_cnt` (`cs_n` = 1 → CMD). APB master: IDLE → SETUP → ACCESS → IDLE, mã bằng `{psel, penable}` |

`apb_slave` không có FSM vì `pready` = 1 (không có wait state).

Quy tắc viết RTL: không gán mặc định ở đầu khối `always`; mọi `if` có `else`; mọi `case` có `default`; mỗi `always @(*)` chỉ gán một tín hiệu; lệnh `dp_*` viết bằng `assign`.

## Cấu trúc thư mục

```
rtl/        mã RTL, mỗi module một file
tb/         4 testbench Verilog đơn giản ban đầu (APB, TX, RX, nối vòng tx → rx)
sim/        filelist.f cho lint và biên dịch (Makefile còn trống)
dv/         bộ test của đội (doi, plan, plan_p3, spi), assertion và lockstep
apb-uart-sinh-vien/  hướng dẫn và khung testbench của giảng viên (public-tests/)
docs/       tài liệu chi tiết (register map, giao thức SPI, giải thích code, testplan, kết quả mô phỏng)
syn/        tổng hợp Yosys và STA trước layout cho apb_uart
pd/         kết quả RTL → GDS của wrapper Tiny Tapeout (sky130, 1×1)
```

| File | Mô tả |
|------|-------|
| [rtl/sync2.v](rtl/sync2.v) | Đồng bộ 2 flip-flop cho đầu vào không đồng bộ |
| [rtl/uart_baud_gen.v](rtl/uart_baud_gen.v) | Bộ chia baud phân số, phát xung `tick` (16 tick/bit) |
| [rtl/uart_tx_ctrl.v](rtl/uart_tx_ctrl.v) | Controller bộ phát |
| [rtl/uart_tx_dp.v](rtl/uart_tx_dp.v) | Datapath bộ phát: đếm tick, đếm bit, chọn bit từ TXDATA, parity, `tx`, `tx_done` |
| [rtl/uart_tx.v](rtl/uart_tx.v) | Bộ phát = controller + datapath |
| [rtl/uart_rx_ctrl.v](rtl/uart_rx_ctrl.v) | Controller bộ thu |
| [rtl/uart_rx_dp.v](rtl/uart_rx_dp.v) | Datapath bộ thu: đếm tick, đếm bit, parity, dữ liệu, cờ lỗi |
| [rtl/uart_rx.v](rtl/uart_rx.v) | Bộ thu = controller + datapath; lấy mẫu tại tick 8, kiểm tra mọi stop bit |
| [rtl/apb_slave.v](rtl/apb_slave.v) | Giao tiếp APB4: xung đọc/ghi, `pready`, `pslverr`, `prdata` |
| [rtl/uart_regs.v](rtl/uart_regs.v) | 7 thanh ghi, giải mã địa chỉ, E1–E5, cờ RX, soft reset, `irq`, `rts_n` |
| [rtl/apb_uart_core.v](rtl/apb_uart_core.v) | Nối `apb_slave`, `uart_regs`, `sync2`, baud, TX, RX |
| [rtl/apb_uart.v](rtl/apb_uart.v) | Top-level theo đặc tả |
| [rtl/spi2apb_ctrl.v](rtl/spi2apb_ctrl.v) | Controller cầu SPI → APB: FSM khung SPI và FSM APB master |
| [rtl/spi2apb_dp.v](rtl/spi2apb_dp.v) | Datapath cầu SPI → APB: phát hiện sườn SCLK, một thanh ghi dịch dùng chung MOSI/MISO/pwdata, thanh ghi APB |
| [rtl/spi2apb.v](rtl/spi2apb.v) | SPI mode 0 slave, khung 56 bit → một giao dịch APB |
| [rtl/tt_um_hust_apb_uart.v](rtl/tt_um_hust_apb_uart.v) | Wrapper Tiny Tapeout |

## Register map

| Offset | Tên    | Truy cập | Mô tả |
|--------|--------|----------|-------|
| `0x00` | TXDATA | R/W | Byte cần phát |
| `0x04` | RXDATA | R   | Byte nhận được; đọc sẽ xoá cờ RX |
| `0x08` | CFG    | R/W | data_bits, stop_bits, parity, tx_dis, rx_dis |
| `0x0C` | CTRL   | W   | start_tx, soft_rst |
| `0x10` | STAT   | R   | tx_done, rx_done, các cờ lỗi, rx_busy |
| `0x14` | BAUD   | R/W | div_int `[11:0]`, div_frac `[15:12]` |
| `0x18` | IER    | R/W | Cho phép ngắt |

Chi tiết từng bit và các điều kiện lỗi xem tại [docs/register_map.md](docs/register_map.md). Định dạng khung SPI xem tại [docs/spi_protocol.md](docs/spi_protocol.md).

## Pinout (Tiny Tapeout)

| Chân        | Hướng | Tín hiệu |
|-------------|-------|----------|
| `ui_in[0]`  | in    | `rx` |
| `ui_in[1]`  | in    | `cts_n` |
| `ui_in[2]`  | in    | `spi_cs_n` |
| `ui_in[3]`  | in    | `spi_sclk` |
| `ui_in[4]`  | in    | `spi_mosi` |
| `uo_out[0]` | out   | `tx` |
| `uo_out[1]` | out   | `rts_n` |
| `uo_out[2]` | out   | `spi_miso` |
| `uo_out[3]` | out   | `tx_done` |
| `uo_out[4]` | out   | `rx_done` |
| `uo_out[5]` | out   | `parity_err` |
| `uo_out[6]` | out   | `irq` |
| `uo_out[7]` | out   | không dùng (0) |

`uio` không dùng.

## Lint và mô phỏng

Lint bằng Verilator:

```sh
verilator --lint-only -Wall --top-module apb_uart -f sim/filelist.f
verilator --lint-only -Wall --top-module tt_um_hust_apb_uart -f sim/filelist.f
```

Biên dịch bằng Icarus Verilog hoặc Questa:

```sh
iverilog -g2012 -c sim/filelist.f
vlog -f sim/filelist.f
```

### Testbench của giảng viên (`apb-uart-sinh-vien/public-tests/`) trên Questa Starter

Phần này ghi lại việc chạy các bước 6, 7 và 8 trong `apb-uart-sinh-vien/HD-testplan-testbench.html`, cùng ba bộ test riêng của đội, trên Questa Altera Starter FPGA Edition 2025.2. Đây là bản Questa miễn phí. Mọi lần chạy dùng RTL hiện tại trong `rtl/`.

**Tóm tắt kết quả (16 và 17/12/2026):** mọi bộ test đều PASS, không lỗi nào.

| Bước | Bộ test | Seed | Kết quả | Thời gian |
|---|---|---|---|---|
| 6 | `public` (20 test P) | 1, 7, 2026 | **PASS 60/60** | 995 s |
| 7 | `doi` (39 test D), có đo độ phủ | 1, 7, 2026 | **PASS 117/117**, độ phủ 100 % | 4 262 s |
| 7 | `doi` trên 10 bản RTL cài lỗi (m1–m9, m12) | 1 | **bắt được 10/10 lỗi** | |
| 8 | `all` (20 test P + 108 test H, mã hoá) | 1, 7 | **PASS 256/256** | 8 130 s |
| 8 | `all` (20 test P + 108 test H, mã hoá) | 2026 | **PASS 128/128** | 1 347 s |
| 8 | `hidden` trên module rỗng (108 test H) | 1 | **108/108 FAIL** như mong đợi | 19 670 s |
| đội | `plan` (21 test) | 1, 7, 2026 | **PASS 63/63** | 747 s |
| đội | `plan_p3` (2 test) | 1 | **PASS 2/2** | 26 s |
| đội | `spi` (25 test) | 1, 7, 2026 | **PASS 75/75** | 385 s |
| 5 | `doi`, `plan`, `plan_p3` có gắn 9 assertion của đội (`doi_checker`) | 1, 7, 2026 | **PASS 182/182**, không assertion nào báo sai | 7 467 s |
| 7 | `spi` có đo độ phủ | 1, 7, 2026 | **PASS 75/75**, `spi2apb_*` và wrapper phủ 100 % | 1 032 s |
| 3 | 20 test P chạy bằng testbench của đội (`files_doi.f` + `doi_checker`) | 1 | **PASS 20/20** | 405 s |
| đội | lockstep so với RTL ở `fb65615` (2 testbench × 6 seed × 2 triệu chu kỳ) | 1, 2, 3, 7, 42, 2026 | **PASS 12/12**, 0 sai khác | 169 s |
| 7 | 12 lỗi M1–M12 dựng lại, chạy test đích | 1 | **22/22 test đích FAIL đúng chỗ** | |
| đội | `plan`, `plan_p3`, `spi` với `+BAUD_IDX` = 7, 8, 9 | 1 | **PASS 3 × 48/48** | 1 387 s |

Sản phẩm của từng bước trong file hướng dẫn được tổng kết ở [example_tests_summary.md](example_tests_summary.md):
- Bước 1: bảng yêu cầu ở [docs/bang_yeu_cau.md](docs/bang_yeu_cau.md).
- Bước 5: danh sách assertion ở [docs/assertions.md](docs/assertions.md).
- Bước 6: bảng kết quả E5 ở [docs/ket_qua_mo_phong.md](docs/ket_qua_mo_phong.md).
- Bước 7: độ phủ và cài lỗi ở [docs/do_phu_va_cai_loi.md](docs/do_phu_va_cai_loi.md).
- `summary.csv` của mọi bộ test ở [docs/results/](docs/results/).

#### Sửa để chạy được trên bản Starter

Testbench của giảng viên viết cho Questa bản đầy đủ. Trên bản Starter có ba chỗ không chạy được, nên đã sửa `Makefile` và `tb/coverage.sv`:

- **Covergroup cần license `svverification`, bản Starter không có nên vsim dừng.** Makefile tự nhận bản Starter (`vsim -version` có chữ "Starter") và biên dịch với `+define+NO_COVERGROUP`. Khi đó `coverage.sv` thay covergroup bằng bộ đếm thường nhưng giữ nguyên các hàm `sample_*()`. Không test nào đọc kết quả covergroup, nên tiêu chí PASS/FAIL không đổi. Trên Questa bản đầy đủ, covergroup vẫn chạy như cũ.
- **Trên Windows, vlog báo lỗi `mkstemp C:/WINDOWS/questatmp`.** Makefile export TMP/TEMP dạng `C:/...` để sửa lỗi này.
- **RTL ở chỗ khác với testbench gốc.** Makefile lấy RTL từ `../../rtl` và bỏ `spi2apb*`, `tt_um_*`, vì hai phần này không thuộc `apb_uart`.

Questa không mở được đường dẫn có ký tự Unicode. Hai lần chạy đầu phải ánh xạ repo sang ổ ảo `Q:` bằng `subst`. Sau khi thư mục `Đại học` được đổi tên thành `University`, các lần chạy đều chạy thẳng từ thư mục gốc, kể cả khi đường dẫn còn dấu cách (`Digital Design`).

Gói test H được mã hoá theo IEEE 1735 bằng khoá Siemens. File hướng dẫn cảnh báo gói này mới chạy thử trên Questa Sim-64 2025.1_2. Bản Starter 2025.2 vẫn giải mã và chạy được.

Bộ test của đội trong `dv/` từng cần `-novopt` trên Questa 10.7c (xem `dv/README.md`). Trên bản Starter 2025.2 thì không cần cờ này.

Với mỗi seed, `make regress` chạy lần lượt các test trong `suites/<suite>.txt`, mỗi test có thư mục `run_<test>_<seed>/` riêng. Một test được tính là PASS khi đạt đủ ba điều kiện:

- vlog biên dịch testbench cùng RTL mà không có Warning hay Error.
- vsim trả về mã 0.
- `sim.log` có dòng `PASS <test>` và không có dòng `FAIL`, `** Error` hay `** Fatal`.

#### Bước 6: bộ `public`

| Ngày | Cách chạy | Kết quả | Thời gian |
|---|---|---|---|
| 15/12/2026 | qua ổ `Q:` | PASS 60/60 | ~23 phút |
| 16/12/2026 | qua ổ `Q:` | PASS 60/60 | 813 s |
| 16/12/2026 (đêm) | trực tiếp, không `subst` | PASS 60/60 | 995 s |

Lần chạy cuối thực hiện 1 697 109 phép kiểm tra, 0 lỗi. Tổng hợp ở `run_regress_20261216_235204_public/summary.csv`.

Ngày 15/12/2026 đã chạy bộ `public` trên module rỗng `tb/stub/apb_uart.v`: các test đều FAIL và assertion `ap_pready_const` báo lỗi. Vậy các assertion SVA vẫn hoạt động trên bản Starter.

#### Bước 7: độ phủ mã và tự cài lỗi (phần D)

Bước 7 dùng bộ test của đội: suite `doi` gồm 39 test D1.01–D7.02 trong `dv/`. Kết quả chạy ngày 17/12/2026.

**Độ phủ mã (D1).** Bộ `doi` chạy 3 seed với `COV=1`, PASS 117/117 với 5 716 677 phép kiểm tra. Sau đó `make cov` gộp 117 file `cov.ucdb`.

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

Công thức D1 lấy mốc 95 %, nên D1 đạt tối đa. Có hai điểm cần biết:
- Hai nhánh `default` của FSM được bọc `// coverage off` nên không tính vào số trên.
- Riêng bộ `public` (60 lần chạy) cũng đạt 100 % ở mọi module.

**Tự cài lỗi (D2).** Độ phủ 100 % chỉ cho biết mọi dòng đã được chạy qua, chứ chưa cho biết test có kiểm tra kết quả của chúng hay không. Để biết điều đó, mình tạo 10 bản RTL, mỗi bản sửa đúng một dòng ở một chức năng của đặc tả. RTL thật không đổi. Mỗi bản chạy bộ `doi` và bộ `public` với seed 1 và `STOP_ON_FAIL=1`.

| # | Chức năng (mục đặc tả) | Lỗi cài | `doi` bắt ở | `public` bắt ở |
|---|---|---|---|---|
| m1 | thanh ghi CFG (4) | `cfg` bỏ bit 6 (`rx_dis`) khi ghi | D1.01: STAT đọc `0x01`, kỳ vọng `0x21` | P1.3 |
| m2 | xoá cờ khi đọc RXDATA (4.5) | đọc RXDATA không xoá `parity_err` | D4.10: còn cờ sau khi đọc RXDATA | P4.3 |
| m3 | pstrb (5.1) | `BAUD[15:8]` ghi theo `pstrb[0]` thay vì `pstrb[1]` | D1.01: BAUD đọc sai | P1.3 |
| m4 | pslverr E2 (5.2) | ghi STAT không báo `pslverr` | D1.01: `pslverr = 0, kỳ vọng 1` khi ghi 0x010 | **không bắt được** |
| m5 | bộ phát (6.1) | đảo parity chẵn và lẻ khi phát | D3.01: `5O1 ... bit parity sai` | P3.1 |
| m6 | bộ thu, stop bit (6.2) | không kiểm stop bit thứ hai | D4.10: `5N2 stop 2 = 0: frame_err = 0` | P4.4 |
| m7 | bộ thu, parity (6.2) | đảo parity chẵn và lẻ khi thu | D2.03 | P4.1 |
| m8 | `rts_n` (6.4) | `rts_n` bỏ qua `rx_dis` | D1.01: assertion `ap_rts_eq` | P2.1 |
| m9 | ngắt (7) | `err_ie` không tính `overrun` | D6.01: `irq = 1 khi overrun (err_ie)` | **không bắt được** |
| m12 | bộ chia baud (4.3) | bộ tích luỹ phần lẻ không cộng dồn | D1.03: độ rộng bit lệch 3,22 % | P3.1 |

Bộ `doi` bắt được cả 10 lỗi. Bộ `public` bắt được 8, bỏ sót m4 và m9. Lỗi m12 được thêm sau, vì m1–m9 chưa có lỗi nào ở mục 4.3. Hai lỗi m10, m11 dùng để kiểm assertion của đội, xem [docs/do_phu_va_cai_loi.md](docs/do_phu_va_cai_loi.md). Bảng này bổ sung cho 12 lỗi M1–M12 mà đội đã cài trước đó, ghi ở mục 7 của `docs/testplan.md`. M1–M12 cũng đã được dựng lại và chạy lại trên bản Starter: 22/22 lần chạy test đích FAIL đúng chỗ.

Lần đầu, phần độ phủ và phần cài lỗi được chạy song song. Một số test FAIL chỉ vì không lấy được license (xem lưu ý license ở cuối mục). Mọi số liệu ở trên lấy từ các lần chạy lại tuần tự.

#### Bước 8: bộ test mã hoá 108 test H (phần A)

`make regress SUITE=all FILES_F=files_hidden.f SEEDS="1 7"` chạy 20 test P và 108 test H với hai seed: **PASS 256/256**, 26 335 688 phép kiểm tra, mất 2 giờ 15 phút. Cả 7 nhóm đều đạt đủ ở cả hai seed:

| Nhóm | G1 | G2 | G3 | G4 | G5 | G6 | G7 |
|---|---|---|---|---|---|---|---|
| Test H đạt (mỗi seed) | 12/12 | 10/10 | 30/30 | 36/36 | 8/8 | 8/8 | 4/4 |

Theo công thức `A = Σ w_g · đạt_g / số test_g` của tiêu chí chấm, điểm phần A ước tính là **40/40** ở cả seed 1 và seed 7. Khi chấm, ban tổ chức dùng seed riêng, nên đây vẫn chỉ là ước tính.

Phần tự kiểm gói trên module rỗng (`RTL=tb/stub/apb_uart.v`) đã chạy đủ 108 test H, seed 1, và cả 108 đều FAIL như mong đợi, tức gói kiểm mã hoá thực sự bắt được một DUT không làm gì. Phần này chạy làm hai đợt: 46 test đầu (H1.01–H3.24) ngày 17/12 buổi sáng, 62 test còn lại (H3.25–H7.04) từ 19:45 đến 22:00 cùng ngày. Tổng cộng 19 670 s; test lâu nhất là H3.23 (3 654 s), vì trên module rỗng test phải chờ watchdog. Kết quả gộp ở [docs/results/hidden_stub_s1.csv](docs/results/hidden_stub_s1.csv).

#### Bộ test riêng của đội: `plan`, `plan_p3`, `spi`

Ba suite này nằm trong `dv/` (xem `dv/README.md`). Lần chạy ngày 17/12/2026 đều PASS:
- **`plan`:** 63/63 (21 test × 3 seed), 27 145 758 phép kiểm tra.
- **`plan_p3`:** 2/2, gồm RX-02 với δ = ±3 % và RX-19 ở các tốc độ cộng điểm.
- **`spi`:** 75/75 (25 test × 3 seed), top `tb_tt_top`, RTL gồm cả `spi2apb*` và `tt_um_hust_apb_uart`.

#### Nơi lưu kết quả

Mọi thư mục dưới đây nằm trong `apb-uart-sinh-vien/public-tests/`. Chúng thuộc diện `run_*` trong `.gitignore`, nên chỉ có trên máy đã chạy:

| Thư mục | Nội dung |
|---|---|
| `run_regress_20261216_235204_public/` | bước 6 |
| `run_step7_doi/` | bước 7: `summary_cov.csv`, `cov_summary.txt`, `cov.txt`, `merged.ucdb`; `mutants/` chứa 12 bản RTL cài lỗi m1–m12 và `summary.csv` của từng bản; `mutants/M1-M12/` chứa 12 bản lỗi M1–M12 của testplan (để riêng vì Windows không phân biệt `M1` với `m1`) |
| `run_step7_public/` | độ phủ của bộ `public` |
| `run_regress_20261217_061238_all/` | bước 8, bộ `all`, seed 1 và 7 |
| `run_regress_20261217_192324_all/` | bước 8, bộ `all`, seed 2026 |
| `run_regress_20261217_082810_hidden/` | bước 8, đợt 1 trên module rỗng (46 test) |
| `run_regress_20261217_194551_hidden_rest/` | bước 8, đợt 2 trên module rỗng (62 test); `logs/` chứa `sim.log` của từng test |
| `run_team_suites/` | `summary.csv` của `plan`, `plan_p3`, `spi`; `spi_merged.ucdb`, `spi_cov.txt` (độ phủ `spi`); `logs/` chứa `sim.log` và `vlog.log` của các lần chạy có `doi_checker` (`*_sva`), `spi` có độ phủ (`*_cov`) và 20 test P trên testbench của đội (`*_doitb`) |

#### Hướng dẫn chạy

Cần có:

- Questa (bản Starter hoặc bản đầy đủ), với `vsim` và `vlog` trong PATH. Ví dụ với bản Altera: `C:\altera_lite\25.1std\questa_fse\win64`.
- `make` và bash. Trên Windows có thể dùng MSYS2: thêm `C:\msys64\usr\bin` vào PATH.
- Đường dẫn tới repo không chứa ký tự có dấu. Dấu cách thì không sao, trừ khi truyền đường dẫn tuyệt đối vào `RTL_DIR`.

Có hai lưu ý về license của bản Starter:

- **Mỗi lúc chỉ chạy được một vsim.** License Starter là nodelocked. Nếu chạy hai lệnh `make` song song, vsim thứ hai báo `License checkout has been disallowed` và test bị tính là FAIL, dù RTL không có lỗi.
- **Chạy từ PowerShell hoặc cmd, không chạy từ Git Bash.** Biến `SALT_LICENSE_FILE` và `SALT_LICENSE_SERVER` không có trong môi trường của Git Bash, nên vsim báo `Unable to checkout a license`.

Mọi lệnh đều chạy trong `apb-uart-sinh-vien/public-tests/`. Makefile tự nhận bản Starter, nên không cần truyền thêm cờ nào.

```sh
cd apb-uart-sinh-vien/public-tests

# Bước 6: bộ công khai với 3 seed (~15-25 phút); một test; tự kiểm trên module rỗng
make regress SUITE=public SEEDS="1 7 2026"
make sim TEST=P1.1 SEED=1
make regress RTL=tb/stub/apb_uart.v

# Bước 8: 128 test P + H với 2 seed (~2 giờ 15 phút); một test H
make regress SUITE=all FILES_F=files_hidden.f SEEDS="1 7"
make sim TEST=H3.07 FILES_F=files_hidden.f

# Xoá các thư mục run_* và file tạm
make clean
```

Bộ test của đội phải chép file của `dv/` vào khung trước. Chỉ có file mới được thêm vào, không file nào của khung bị ghi đè. Muốn giữ repo sạch thì nên làm trên một bản sao của `public-tests/`, như lần chạy này.

```sh
cp -r ../../dv/tb ../../dv/suites ../../dv/files_*.f .

# Bước 7: độ phủ (~70 phút), in bảng theo module, chi tiết ở cov.txt
make regress SUITE=doi FILES_F=files_doi.f SEEDS="1 7 2026" COV=1
make cov

# Bước 7: cài lỗi, chép RTL sang thư mục khác, sửa một dòng, rồi chạy
make regress SUITE=doi FILES_F=files_doi.f SEEDS=1 STOP_ON_FAIL=1 RUNTAG=_m1 RTL="<các file .v của bản lỗi>"

# Bước 5: gắn thêm 9 assertion của đội (doi_checker) bằng cách thêm doi_top vào TOP
make regress SUITE=doi FILES_F=files_doi.f SEEDS="1 7 2026" TOP="tb_top doi_top"

# Bước 3: 20 test P chạy bằng testbench của đội
make regress SUITE=public FILES_F=files_doi.f TOP="tb_top doi_top"

# plan, plan_p3, spi (spi cần cả RTL của cầu SPI và wrapper, nên truyền đủ danh sách file)
make regress SUITE=plan    FILES_F=files_plan.f SEEDS="1 7 2026" TOP="tb_top doi_top"
make regress SUITE=plan_p3 FILES_F=files_plan.f TOP="tb_top doi_top"
make regress SUITE=spi     FILES_F=files_spi.f TOP=tb_tt_top RTL="<mọi file rtl/*.v>" SEEDS="1 7 2026"
```

Muốn đọc kết quả thì xem các file sau:

- **Dòng cuối trong output của `make regress`:** in `PASS=<n> FAIL=<m>` và đường dẫn tới `run_regress_<thời gian>_<suite>/summary.csv`. Mỗi test là một dòng trong file này, gồm các cột `test, seed, checks, errors, result, seconds`.
- **Khi một test FAIL:** lỗi biên dịch nằm ở `run_<test>_<seed>/vlog.log`, lỗi mô phỏng nằm ở `run_<test>_<seed>/sim.log`.
- **Thêm `STOP_ON_FAIL=1`** nếu muốn regression dừng ngay ở test FAIL đầu tiên.

Nếu đường dẫn có ký tự có dấu và không đổi tên được thì ánh xạ repo sang ổ ảo trong PowerShell hoặc cmd, rồi chạy từ ổ đó:

```bat
subst Q: "<thư mục repo>"
cd /d Q:\apb-uart-sinh-vien\public-tests
make regress SUITE=public SEEDS="1 7 2026"
subst Q: /D
```

## Physical design (Tiny Tapeout)

`tt_um_hust_apb_uart` đã harden xong trên sky130, ô 1×1, 25 MHz: setup và hold đạt ở cả 9 corner, DRC = 0, LVS khớp, antenna = 0, test RTL và gate-level đều qua. Số liệu chi tiết, báo cáo và GDS ở [pd/README.md](pd/README.md).

## Cách hiểu đặc tả ở các điểm chưa rõ

- `rts_n = 1` trong reset (tới sườn lên `pclk` đầu tiên sau khi thả) và trong 2 chu kỳ của soft reset. Ngoài các khoảng đó `rts_n = rx_dis | rx_done`, tổ hợp, cùng chu kỳ với STAT.
- Ghi CTRL có `soft_rst = 1` không bao giờ báo `pslverr` (bỏ qua E3), và `start_tx` bị bỏ qua.
- E3 cho TXDATA: ghi TXDATA khi `tx_done = 0` chỉ lỗi nếu `pstrb[0] = 1`. Với `pstrb[0] = 0`, lệnh ghi không báo lỗi và không đổi TXDATA (SI-04 trong `reg_model.sv`).
- `soft_rst` đưa **mọi** thanh ghi (kể cả TXDATA, RXDATA, các cờ STAT) về giá trị reset.
- `start_tx` khi `CFG.tx_dis = 1` bị bỏ qua, `tx_done` giữ 1.
- Đọc RXDATA cùng chu kỳ với lúc một ký tự mới hoàn tất: ký tự mới được nhận, không báo overrun.
- Bộ thu lấy mẫu mọi stop bit (stop thứ nhất của khung 2 stop đếm đủ 16 tick) và về IDLE ngay sau khi lấy mẫu stop bit cuối, để không lỡ start bit của khung kế khi bên phát nhanh hơn (đặc tả mục 6.2).

## License

Chưa chọn.
