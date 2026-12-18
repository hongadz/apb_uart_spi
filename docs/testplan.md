# Test plan — `apb_uart` và cầu `spi2apb`

Test plan này kiểm đủ ba phần: tập thanh ghi (kèm `pslverr`, ngắt, reset), bộ phát TX, bộ thu RX, và cầu SPI → APB trong wrapper `tt_um_hust_apb_uart`.

Nguồn đặc tả:
- `02-SPEC-APB-UART-DDAS.md` bản 1.2, trích qua tài liệu hướng dẫn tương tác (đặc tả 1.1) và README của `public-tests/`.
- `docs/register_map.md`, `docs/spi_protocol.md`.
- Mục "Cách hiểu đặc tả" trong `README.md`.

Số mục đặc tả ghi trong cột **Spec** theo cách đánh số của đặc tả.

## 0. Quy ước

| Thành phần | Quy ước |
|---|---|
| Mã mục kiểm (cũng là tên test) | `REG-xx` thanh ghi và APB, `ERR-xx` lỗi `pslverr`, `IRQ-xx` ngắt, `RST-xx` reset, `TX-xx` bộ phát, `RX-xx` bộ thu, `SPI-xx` cầu SPI, `SYS-xx` tích hợp |
| Ưu tiên | **P1**: bắt buộc, ảnh hưởng điểm test ẩn H. **P2**: nên có, tăng độ phủ. **P3**: cộng điểm hoặc tình huống góc |
| Trạng thái | **Có**: test hiện có đã kiểm đủ. **Một phần**: có test nhưng thiếu ý. **Thiếu**: chưa có test. **Test `X`**: mục từng Thiếu hoặc Một phần, nay có test mới tên X (xem mục 9) |
| Test hiện có | `Px.y`: bộ công khai `public-tests/tb/tests`. `Dx.yy`: bộ của đội `dv/tb/doi` |
| Môi trường | Khung SV của `public-tests/` (ApbMaster, RegModel, UartExtTx/Rx, Scoreboard, tb_checker). Phần SPI cần một top mới nối `tt_um_hust_apb_uart` (mục 5.1) |
| Clock | `pclk` 25 MHz (40 ns) |
| Seed hồi quy | 1, 7, 2026 |

Tốc độ baud dùng trong test:
- Bắt buộc: 2 400, 4 800, 9 600, 19 200, 38 400, 57 600, 115 200.
- Cộng điểm: 230 400, 460 800, 921 600.

24 dạng khung = 4 độ dài dữ liệu (5–8 bit) × 3 kiểu parity (không, lẻ, chẵn) × 2 số stop bit (1, 2).

---

## 1. Thanh ghi và giao tiếp APB

### 1.1 Giao thức APB và giá trị reset

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| REG-01 | 2 | Đầu ra trong và sau reset | Giữ `presetn` = 0 trong 5 chu kỳ rồi thả | `tx`=1, `rts_n`=1, `irq`=0, `pslverr`=0, `pready`=1 | P1 | P1.1 | Có |
| REG-02 | 4 | Giá trị reset của 7 thanh ghi | Đọc 0x00–0x18 ngay sau reset | TXDATA=0, RXDATA=0, CFG=0, CTRL=0, STAT=0x1, BAUD=0x900D, IER=0 | P1 | P1.2, D1.01 | Có |
| REG-03 | 5.1 | `pready` luôn bằng 1, không có wait state | Mọi giao dịch | Assertion `ap_pready_const` | P1 | checker | Có |
| REG-04 | 5.1 | `prdata` và `pslverr` chỉ có nghĩa ở pha truy cập; thanh ghi đổi ở sườn kết thúc pha truy cập | Kéo dài pha setup (`setup_cycles` > 0); xen chu kỳ idle | Không thanh ghi nào đổi trong pha setup; `pslverr` = 0 ngoài pha truy cập | P1 | D1.01 (chỉ xen idle ngẫu nhiên, `idle_mode` = 2) | **Test `REG-04`** |
| REG-05 | 5.1 | Giao dịch liên tiếp không chèn idle | Ghi rồi đọc lại liền nhau ở mọi thanh ghi | Đọc thấy giá trị vừa ghi | P1 | D1.01 | Có |
| REG-06 | 5.1 | `psel` = 0 thì không có tác dụng | Lái `penable`, `pwrite`, `paddr`, `pwdata` trong khi `psel` = 0 | Không thanh ghi nào đổi; RXDATA không bị xoá cờ | P2 | — | **Test `REG-06`** |

### 1.2 Đọc, ghi và byte lane

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| REG-10 | 4, 5.1 | Đọc, ghi TXDATA, CFG, BAUD, IER | Ghi giá trị ngẫu nhiên rồi đọc lại | Khớp mô hình, bit rfu đọc bằng 0 | P1 | P1.3, D1.02 | Có |
| REG-11 | 5.1 | Đủ 16 tổ hợp `pstrb` | Mỗi thanh ghi RW × 16 tổ hợp `pstrb` | Chỉ byte được chọn thay đổi | P1 | D1.02 | Có |
| REG-12 | 5.1 | `pstrb` = 0000 | Ghi 0xFFFF_FFFF | Không đổi, không lỗi | P1 | P1.3 | Có |
| REG-13 | 4 | Bit rfu ghi vào không có tác dụng | Ghi 1 vào mọi bit rfu | Đọc lại bằng 0, chức năng không đổi | P1 | D1.02 | Có |
| REG-14 | 4.4 | CTRL đọc luôn trả về 0 | Ghi CTRL rồi đọc lại | 0 | P1 | P1.2, D1.04 | Có |
| REG-15 | 4.4 | `start_tx` cần `pstrb[0]`, `soft_rst` cần `pstrb[1]`; các bit khác của CTRL không tác dụng | Ma trận `pstrb` × giá trị bit | Đúng hành vi | P1 | D1.04 | Có |
| REG-16 | 4.2 | STAT.`tx_dis` và STAT.`rx_dis` là bản sao của CFG | Ghi CFG.tx_dis, CFG.rx_dis | STAT[4], STAT[5] theo CFG | P1 | D3.09, D4.11 | Có |
| REG-17 | 4.1 | RXDATA khi N < 8 | Nhận khung 5, 6, 7 bit | Các bit [7:N] = 0 | P1 | P4.1, D4.01–07 | Có |
| REG-18 | 4.5 | Đọc STAT không có tác dụng phụ | Đọc STAT nhiều lần khi có cờ | Cờ giữ nguyên | P1 | P4.5 | Có |
| REG-19 | 4.3 | BAUD = 0xFFFF (D lớn nhất: div_int = 4095, div_frac = 15) | Ghi BAUD = 0xFFFF, phát một khung ngắn | Độ rộng bit = 16·4095 + 15 chu kỳ | P3 | — | **Test `REG-19`** |

### 1.3 Lỗi `pslverr` E1–E5

Một lệnh ghi bị báo `pslverr` thì không thanh ghi nào được thay đổi. Mỗi test ERR phải kiểm cả điều này.

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| ERR-01 | 5.2 E1 | Địa chỉ ngoài bảng | Đọc và ghi 0x1C, 0x20, 0x800, 0xFFC | `pslverr`=1, đọc trả 0, không thanh ghi nào đổi | P1 | P2.1, D2.01 | Có |
| ERR-02 | 5.2 E1 | Địa chỉ không căn word | Đọc và ghi 0x01, 0x02, 0x03, 0x06, 0x13 | Như ERR-01 | P1 | P2.1, D2.01 | Có |
| ERR-03 | 5.2 E1 | Đọc RXDATA ở địa chỉ không căn word, ví dụ 0x05 | Có `rx_done` = 1, đọc 0x05 | Lỗi E1; cờ RX **không** bị xoá | P1 | — | **Test `ERR-03`** |
| ERR-04 | 5.2 E2 | Ghi RXDATA, STAT | Mọi `pstrb` | `pslverr`=1, cờ và dữ liệu giữ nguyên | P1 | D2.01 | Có |
| ERR-05 | 5.2 E3 | Ghi TXDATA khi `tx_done` = 0 | Đang phát, ghi với các `pstrb` | Lỗi, TXDATA giữ giá trị cũ, chỉ một khung ra `tx` | P1 | P2.2, D2.02 (ma trận 16 `pstrb`) | Có |
| ERR-06 | 5.2 E3 | Ghi CTRL có `start_tx` khi `tx_done` = 0 | `pstrb[0]` = 1 và `pwdata[0]` = 1 thì lỗi; `pstrb[0]` = 0 hoặc `pwdata[0]` = 0 thì không lỗi | Đúng ma trận | P1 | P2.2, D2.02 | Có |
| ERR-07 | 5.2 E3 | `soft_rst` + `start_tx` khi đang phát | Ghi CTRL = 0x101 | Không lỗi, reset mềm thực hiện, `tx` = 1 sau ≤ 2 chu kỳ, không có khung mới | P1 | D2.02, D6.05, **ERR-07** | Có |
| ERR-08 | 5.2 E4 | Ghi CFG hoặc BAUD khi đang phát | CFG lane 0; BAUD lane 0, 1 | Lỗi; lane khác không lỗi | P1 | D2.02 | Có |
| ERR-09 | 5.2 E4 | Ghi CFG hoặc BAUD khi đang thu (`rx_busy`=1) | Như ERR-08 | Như ERR-08 | P1 | D2.03 | Có |
| ERR-10 | 5.2 E4 | Ghi CFG và BAUD khi `rx_done` = 1 nhưng `rx_busy` = 0 | Ghi sau khi khung đã xong | **Không** lỗi | P2 | — | **Test `ERR-10`** |
| ERR-11 | 5.2 E5 | Ghi BAUD có `div_int` = 0 sau khi ghép lane | 0x0000, 0xF000, ghi lane 0 = 0 khi div_int[11:8] = 0 | Lỗi, BAUD giữ nguyên | P1 | P2.3, D2.04 | Có |
| ERR-12 | 5.2 | Một lệnh ghi thoả nhiều điều kiện lỗi cùng lúc (E3+E4, E4+E5) | Ghi BAUD = 0 khi đang phát | Một xung `pslverr`, không thanh ghi nào đổi | P2 | D2.02 (một phần) | **Test `ERR-12`** |
| ERR-13 | 5.2 | Lệnh đọc hợp lệ không bao giờ lỗi | Đọc 7 thanh ghi ở mọi trạng thái | `pslverr` = 0 | P1 | D1.01 | Có |

### 1.4 Ngắt `irq`

Công thức:

```
irq = (tx_done_ie & tx_done) | (rx_done_ie & rx_done) | (err_ie & (parity_err | frame_err | overrun))
```

`irq` phải phản ánh thay đổi trong tối đa 2 chu kỳ `pclk`.

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| IRQ-01 | 7 | `tx_done_ie` | Bật IER khi rảnh, start_tx, chờ hết khung | `irq` 1 → 0 → 1, mỗi lần đổi trong ≤ 2 chu kỳ | P1 | P6.1 | Có |
| IRQ-02 | 7 | `rx_done_ie` | Nhận một khung, đọc RXDATA | `irq` lên sau `rx_done`, xuống sau khi đọc | P1 | D6.01 | Có |
| IRQ-03 | 7 | `err_ie` với từng nguồn: parity, frame, overrun | Lần lượt từng lỗi | `irq` = 1; đọc RXDATA thì về 0 | P1 | D6.01 | Có |
| IRQ-04 | 7 | IER = 0 chặn mọi nguồn; mỗi bit IER chỉ cho nguồn của nó | Cho 8 giá trị IER × các nguồn | Đúng bảng chân lý | P1 | D6.02 | Có |
| IRQ-05 | 7 | Bật IER khi nguồn đã sẵn bằng 1 | Có `rx_done` = 1 rồi mới ghi IER | `irq` lên trong ≤ 2 chu kỳ | P2 | P6.1 (chỉ tx) | **Test `IRQ-05`** |
| IRQ-06 | 7 | `irq` không có xung nhiễu | Song công 120 ký tự mỗi chiều, IER = 0x7, 10 % khung lỗi | `irq` không X; mỗi mức kéo dài ≥ 1 chu kỳ | P2 | — | **Test `IRQ-06`** |

### 1.5 Reset cứng và reset mềm

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| RST-01 | 2, 4 | `presetn` giữa khung TX và RX | Kéo reset khi đang phát và đang thu | Thanh ghi về reset; `tx`=1, `rts_n`=1, `irq`=0; không nhận khung rác | P1 | D1.03 | Có |
| RST-02 | 6.5 | `soft_rst` khi rảnh | Ghi CFG, BAUD, IER, TXDATA rồi `soft_rst` | Mọi thanh ghi về reset; lệnh APB hợp lệ từ chu kỳ thứ 3 | P1 | P6.2 | Có |
| RST-03 | 6.5 | `soft_rst` giữa khung TX | Sau 3,5–4,5 bit | `tx`=1 ngay, `tx_done`=1, không còn bit nào ra | P1 | P3.4, D6.03 | Có |
| RST-04 | 6.5 | `soft_rst` giữa khung RX | Sau 4,5 bit | `rx_busy`=0, không có `rx_done`; khung tiếp theo nhận đúng | P1 | D6.04 | Có |
| RST-05 | 6.5 | `soft_rst` xoá cờ RX và RXDATA | Có `rx_done`, `parity_err`, `overrun` rồi `soft_rst` | STAT = 0x1, RXDATA = 0 | P1 | P6.2 (một phần) | **Test `RST-05`** |
| RST-06 | 6.5 | `soft_rst` không bao giờ báo `pslverr` | Mọi `pstrb` có `pstrb[1]` = 1, ở mọi trạng thái | `pslverr` = 0 | P1 | D6.05 | **Test `RST-06`** |
| RST-07 | 4.3, 6.5 | Bộ chia baud không mang trạng thái cũ sau `soft_rst` và `presetn` giữa khung | BAUD = 0xB028, reset ở 3,3 và 4,7 bit, rồi phát 0x55 | Mọi bit của khung sau dài đúng 16·div_int + div_frac chu kỳ | P2 | — | **Test `RST-07`** |

---

## 2. Bộ phát TX

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| TX-01 | 6.1 | 24 dạng khung × 7 tốc độ bắt buộc | Dữ liệu ngẫu nhiên kèm 0x00, 0xFF, 0x55, 0xAA | Start, dữ liệu LSB trước, parity, stop đúng; độ rộng bit lệch ≤ ±1 % | P1 | P3.1, D3.01–07 | Có |
| TX-02 | 4.3 | 3 tốc độ cộng điểm | 230 400, 460 800, 921 600 baud | Như TX-01 | P3 | D3.10 | Có |
| TX-03 | 6.1 | N < 8 chỉ phát `tx_data[N−1:0]` | TXDATA = 0xFF với 5N1, kiểm bit cao không ra | Đúng N bit | P1 | D3.01–07 | Có |
| TX-04 | 6.1 | Parity chẵn và lẻ ở mọi số bit 1 | Dữ liệu có số bit 1 từ 0 tới N | Parity đúng | P1 | D3.01–07 | Có |
| TX-05 | 4.3 | Bộ chia phân số: mỗi bit dài đúng 16·div_int + div_frac chu kỳ | div_frac = 0, 1, 8, 15; div_int = 1, 2, 13, 4095 | Đo độ rộng **từng bit** (không lấy trung bình); trong 16 bit liên tiếp tổng đúng | P2 | — | **Test `TX-05`** |
| TX-06 | 4.3 | Hệ số chia nhỏ nhất | div_int = 1 (D = 1, f_pclk/16) và div_int = 2 | Khung đúng | P3 | — | **Test `TX-06`** |
| TX-07 | 6.3 | Thời điểm `tx_done` | Đọc STAT liên tục | `tx_done`=0 ngay sau start_tx, =1 trong [t_end − 2T, t_end + 6T] | P1 | P3.2, D3.08 | Có |
| TX-08 | 6.3 | `cts_n` = 1 trước khi phát | start_tx khi `cts_n`=1 | Không có khung, `tx_done`=0; hạ `cts_n` thì phát | P1 | P3.3, D3.09 | Có |
| TX-09 | 6.3 | `cts_n` lên 1 giữa khung | Sau 3,5 bit | Khung phát đủ | P1 | P3.3 | Có |
| TX-10 | 6.3 | `cts_n` không đồng bộ, đổi ngẫu nhiên, có xung ngắn dưới 1 chu kỳ | 40 ký tự, `cts_n` lệch pha so với `pclk` | Khung đúng; không khung thừa; start bit chỉ khi `cts_n` đã bằng 0 trong ≤ 1 tick + 6 chu kỳ trước đó | P2 | — | **Test `TX-10`** |
| TX-11 | 4.2 | `tx_dis` = 1 | start_tx | Bỏ qua, `tx_done` giữ 1, không có khung | P1 | D3.09 | Có |
| TX-12 | 4.2 | Bật `tx_dis` lúc đang chờ `cts_n` | start_tx khi `cts_n`=1, rồi ghi CFG.tx_dis | Lỗi E4 (đang bận), khung vẫn chờ | P2 | — | **Test `TX-12`** |
| TX-13 | 6.1 | Khung nối tiếp: start_tx ngay khi `tx_done` = 1 | Phát 10 khung liền nhau | Không có khoảng nghỉ thừa ngoài stop bit; không mất khung | P1 | P7.1, D7.01 | Có |
| TX-14 | 6.1 | Đổi CFG và BAUD giữa hai khung | Mỗi khung một cấu hình | Khung sau dùng cấu hình mới | P1 | D3.01–07, D7.02 | Có |
| TX-15 | 6.1 | Đường `tx` khi rảnh | Theo dõi trong toàn bộ test | `tx` = 1 ngoài khung, không có xung nhiễu | P1 | UartExtRx (khung thừa) | Có |
| TX-20 | 4.3, 6.1 | Độ lệch khi phát liên tục ở tốc độ cao | 100 ký tự nạp ngay khi `irq` (tx_done) lên × 5N1, 8N1, 8O1, 8E2 × 115 200 … 921 600 baud; ghi mọi sườn trên `tx` | Mọi sườn đúng ở bội số của L = 16·div_int + div_frac tính từ start (lệch 0 chu kỳ, cả khung thứ 100); stop bit đủ n·L; sai số tốc độ trong ±1 %; bộ thu danh định nhận đúng | P2 | — | **Test `TX-20`** |

---

## 3. Bộ thu RX

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| RX-01 | 6.2 | 24 dạng khung × 7 tốc độ × δ ∈ {−2 %, 0, +2 %} | Bên ngoài phát chùm khung | RXDATA đúng, không có cờ lỗi | P1 | P4.1, D4.01–07 | Có |
| RX-02 | 6.2 | Biên dung sai | δ = ±3 % × 24 dạng khung, ở 9 600 và 115 200 baud | Nhận đúng (biên lý thuyết là 3,80 % và 4,61 %) | P3 | — | **Test `RX-02`** |
| RX-03 | 6.2 | Lấy mẫu giữa bit, kiểm tra lại start bit ở tick 8 | Xung thấp 0,05; 0,20; 0,30; 0,39 bit | Không tạo khung, STAT = 0x1 | P1 | P4.2, D4.09 | Có |
| RX-04 | 6.2 | Xung nhiễu ngắn **giữa** bit dữ liệu (xa điểm lấy mẫu) | Glitch ở 1/4 bit | Dữ liệu đúng | P2 | D0 lib (có tiện ích) | **Test `RX-04`** |
| RX-05 | 6.2 | Lỗi parity chẵn và lẻ | Tiêm lỗi parity | `parity_err`=1, `rx_done`=1, dữ liệu vẫn vào RXDATA | P1 | P4.3, D4.10 | Có |
| RX-06 | 6.2 | Lỗi khung: stop 1 = 0; stop 2 = 0; cả hai = 0 | Mọi dạng khung | `frame_err`=1, RXDATA đúng | P1 | P4.4, D4.10 | Có |
| RX-07 | 6.2 | Parity sai và stop sai cùng một khung | Tiêm cả hai lỗi | Cả hai cờ bằng 1 | P2 | D4.10 | Có |
| RX-08 | 6.2 | Overrun | Hai khung liền nhau không đọc | `overrun`=1, RXDATA giữ khung đầu | P1 | P5.1, D5.01 | Có |
| RX-09 | 6.2 | Đọc RXDATA cùng chu kỳ khung mới hoàn tất | Căn lệnh đọc trùng sườn `rx_done` (quét ±3 chu kỳ) | Khung mới được nhận, không báo overrun | P2 | — | **Test `RX-09`** |
| RX-10 | 4.5 | Đọc RXDATA xoá 4 cờ từ chu kỳ sau | Mỗi loại cờ | Lần đọc STAT liền sau thấy cờ bằng 0 | P1 | P4.5 | Có |
| RX-11 | 6.2 | Khung thứ ba sau overrun | Đọc RXDATA rồi gửi khung mới | Nhận bình thường | P1 | P5.1 | Có |
| RX-12 | 4.5, 6.2 | Thời điểm `rx_busy` và `rx_done` | 24 dạng ở 115 200; vài dạng ở 9 600, 2 400 | `rx_busy` lên sau start, xuống ở giữa stop bit cuối | P1 | D4.08 | Có |
| RX-13 | 6.2 | Về IDLE ngay giữa stop bit cuối | Bên phát nhanh +2 %, khung liền nhau không nghỉ | Không lỡ start bit của khung sau | P1 | D4.04–07, RX-20 | Có (D4.01–03 và P4.1 không bắt được lỗi "về IDLE cuối stop bit", xem M11) |
| RX-14 | 4.2 | `rx_dis` = 1 | Khung trên `rx` | Bị bỏ qua, `rts_n`=1, STAT.rx_dis=1 | P1 | D4.11 | Có |
| RX-15 | 4.2 | Bật `rx_dis` khi đang thu | Ghi CFG.rx_dis giữa khung | Lỗi E4 (do `rx_busy`), khung vẫn nhận hết | P2 | D2.03 | Có |
| RX-16 | 6.2 | Đường `rx` giữ 0 (break) | Giữ 0 trong 3 độ dài khung | Đúng một khung có `frame_err`; không bắt khung giả khi `rx` lên lại | P1 | D4.12 | Có |
| RX-17 | 6.2 | `rx` = 0 ngay khi thả reset | Thả `presetn` khi `rx` đang 0 | Không nhận khung rác | P1 | D1.03 | Có |
| RX-18 | 6.4 | `rts_n` | Rảnh → nhận khung → đọc RXDATA; `rx_dis` | `rts_n` = `rx_dis` \| `rx_done` | P1 | P5.2, D5.02 | Có |
| RX-19 | 4.3, 6.2 | 3 tốc độ cộng điểm ở bộ thu | 24 dạng khung × 230 400, 460 800, 921 600 baud × δ ∈ {−2 %, 0, +2 %}, mỗi dạng 2 khung liền nhau | RXDATA đúng, không có cờ lỗi | P3 | — | **Test `RX-19`** |
| RX-20 | 6.2, 4.3 | Khung liền nhau không nghỉ ở tốc độ cao | 100 khung liền × 5N1, 8N1, 8O1, 8E2 × 115 200 … 921 600 baud × δ ∈ {−2 %, 0, +2 %} | Đủ khung, dữ liệu đúng, không cờ lỗi (độ lệch không tích luỹ qua các khung) | P2 | — | **Test `RX-20`** |

---

## 4. Tích hợp APB–UART

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Test hiện có | Trạng thái |
|---|---|---|---|---|---|---|---|
| SYS-01 | 1, 6 | Song công | 100 và 1 000 ký tự mỗi chiều; bên ngoài tuân `rts_n` | Không mất ký tự, không có cờ lỗi | P1 | P7.1, D7.01 | Có |
| SYS-02 | 1, 6 | Song công, cấu hình ngẫu nhiên, 10 % khung bị tiêm lỗi | 4 đợt × 250 ký tự | Scoreboard khớp | P1 | D7.02 | Có |
| SYS-03 | 1 | Vòng lặp `tx` → `rx` | Nối `tx` vào `rx` (loopback), 24 dạng khung | RXDATA = TXDATA | P2 | — | **Test `SYS-03`** |

---

## 5. Cầu SPI → APB (`spi2apb` trong `tt_um_hust_apb_uart`)

Mọi mục SPI dưới đây đã có test trong suite `spi` (`dv/tb/spi/`, top `tb_tt_top`). Lần chạy ngày 17/12/2026 trên Questa Starter 2025.2 PASS 75/75 (25 test × seed 1, 7, 2026). Môi trường ở mục 5.1 là thiết kế ban đầu. Bản đã làm được mô tả trong `dv/README.md`.

### 5.1 Môi trường cần thêm

- **Top mới `tb_tt_top.sv`**: nối `tt_um_hust_apb_uart` theo pinout trong README. Nối song song bus APB nội bộ ra một `apb_if` thụ động để theo dõi giao dịch.
- **Class `SpiMaster`** (mode 0, MSB trước):
  - Có tham số `sclk_half_ns` (mặc định 200 ns, tức 2,5 MHz) và độ lệch pha so với `pclk`.
  - Có `bits_sent` để huỷ khung ở bit bất kỳ.
  - Có tuỳ chọn khoảng chờ trước sườn SCLK đầu tiên và sau sườn cuối cùng.
  - Đổi MOSI ở sườn xuống, lấy mẫu MISO ở sườn lên.
- **Class `SpiRegModel`**: tái dùng RegModel. Mọi lệnh ghi qua SPI có `pstrb` = 4'hF; `paddr = {a[3:0], 2'b00}`.
- **Monitor APB nội bộ**: đếm số giao dịch và ghi lại thời điểm của từng giao dịch so với sườn SCLK.
- **Assertion**: `spi_miso` = 0 khi `spi_cs_n` = 1 (theo chân thô); `uio_oe` = 0; `uo_out[7]` = 0.

### 5.2 Mục kiểm

| ID | Spec | Mục kiểm | Kích thích | Tiêu chí đạt | Ưu tiên | Trạng thái |
|---|---|---|---|---|---|---|
| SPI-01 | 11 | Ghi đủ 7 địa chỉ | `{1,000,a}` với a = 0…6, dữ liệu ngẫu nhiên | Đúng một giao dịch APB ghi, `paddr`, `pwdata` đúng, `pstrb` = F; B6 = `{cmd_err=0, pslverr}` khớp mô hình | P1 | **Test `SPI-01`** |
| SPI-02 | 11 | Đọc đủ 7 địa chỉ | `{0,000,a}` | MISO B2–B5 = `prdata`; B0, B1 = 0x00; B6 đúng | P1 | **Test `SPI-02`** |
| SPI-03 | 11 | Ví dụ trong đặc tả | `80 00 00 00 00 41 00` rồi đọc STAT `04 …` | Phát 0x41 trên `tx`; MISO khớp | P1 | **Test `SPI-03`** |
| SPI-04 | 11 | Địa chỉ ngoài bảng | a = 7 (0x1C) và a = 8…15 | Có giao dịch APB; B6 `pslverr` = 1 (E1); đọc trả 0 | P1 | **Test `SPI-04`** |
| SPI-05 | 11 | `cmd[6:4]` ≠ 000 | 7 giá trị khác 0, cả đọc và ghi | **Không** có giao dịch APB; B6 `cmd_err` = 1; thanh ghi không đổi | P1 | **Test `SPI-05`** |
| SPI-06 | 11 | `pslverr` từ lõi trả về B6 | Gây lỗi E2 (ghi STAT), E3 (ghi TXDATA khi đang phát), E4 (ghi CFG khi đang thu), E5 (BAUD = 0) | B6[0] = 1, thanh ghi giữ nguyên | P1 | **Test `SPI-06`** |
| SPI-07 | 11 | Thời điểm giao dịch đọc | Đọc STAT; monitor APB | Giao dịch sau sườn lên SCLK thứ 8, xong trước bit 16 | P1 | **Test `SPI-07`** |
| SPI-08 | 11 | Thời điểm giao dịch ghi | Ghi IER | Giao dịch sau sườn lên SCLK thứ 48; `pslverr` có mặt ở bit 55 | P1 | **Test `SPI-08`** |
| SPI-09 | 11 | Huỷ lệnh ghi trước bit 48 | `cs_n` lên ở bit 8, 20, 40, 47 | Không có giao dịch APB, thanh ghi không đổi | P1 | **Test `SPI-09`** |
| SPI-10 | 11 | Huỷ lệnh ghi sau bit 48 | `cs_n` lên ở bit 48, 50, 55 | Giao dịch đã chạy, thanh ghi đổi | P1 | **Test `SPI-10`** |
| SPI-11 | 11 | Huỷ lệnh đọc RXDATA sau bit 8 | Có `rx_done` = 1, đọc RXDATA, `cs_n` lên ở bit 12 | Cờ RX bị xoá (tác dụng phụ vẫn xảy ra) | P1 | **Test `SPI-11`** |
| SPI-12 | 11 | Huỷ lệnh đọc trước bit 8 | `cs_n` lên ở bit 4, 7 | Không có giao dịch, cờ giữ nguyên | P1 | **Test `SPI-12`** |
| SPI-13 | 11 | Khung mới sau khi huỷ | Huỷ ở bit k rồi gửi khung đầy đủ | Bộ đếm bit về 0, khung sau đúng | P1 | **Test `SPI-13`** |
| SPI-14 | 11 | MISO = 0 khi `cs_n` = 1 | Theo dõi suốt test, kể cả ngay sau `cs_n` lên giữa byte dữ liệu | Assertion không vi phạm | P1 | **Test `SPI-14`** |
| SPI-15 | 11 | MISO đổi ở sườn xuống, ổn định ở sườn lên | Đo thời điểm MISO đổi | Không đổi trong nửa chu kỳ SCLK cao | P1 | **Test `SPI-15`** |
| SPI-16 | 11 | Tần số SCLK lớn nhất | `sclk_half` = 5·T_pclk (2,5 MHz), lệch pha 0…39 ns so với `pclk` | Mọi khung đúng | P1 | **Test `SPI-16`** |
| SPI-17 | 11 | SCLK chậm và không đều | 100 kHz; độ rộng nửa chu kỳ ngẫu nhiên ≥ 5·T_pclk | Mọi khung đúng | P2 | **Test `SPI-17`** |
| SPI-18 | 11 | SCLK, MOSI đổi khi `cs_n` = 1 | Lái SCLK và MOSI ngẫu nhiên khi `cs_n` = 1 | Không có giao dịch APB, khung kế tiếp đúng | P1 | **Test `SPI-18`** |
| SPI-19 | 11 | Khung liền nhau | `cs_n` nghỉ tối thiểu (vài chu kỳ `pclk`) giữa các khung; 200 khung ngẫu nhiên | Scoreboard khớp | P1 | **Test `SPI-19`** |
| SPI-20 | 11 | Nhiều hơn 56 sườn SCLK trong một lần `cs_n` = 0 | 64 sườn | Đúng một giao dịch; bit thừa không gây giao dịch thứ hai (ghi lại hành vi đã chọn) | P2 | **Test `SPI-20`** |
| SPI-21 | 2 | `rst_n` giữa khung SPI | Reset ở bit 30 | FSM SPI và APB về IDLE; khung sau đúng | P1 | **Test `SPI-21`** |
| SPI-22 | 11 | `soft_rst` qua SPI | Ghi CTRL = 0x100 khi đang phát | B6 `pslverr` = 0; lõi về reset; cầu SPI vẫn hoạt động | P1 | **Test `SPI-22`** |
| SPI-23 | 2 | Pinout của wrapper | So `uo_out[3..6]` với STAT và `irq` | `tx_done`, `rx_done`, `parity_err`, `irq` khớp; `uo_out[7]` = 0; `uio_oe` = 0 | P1 | **Test `SPI-23`** |
| SPI-24 | 10 | Luồng RP2040 → SPI → UART | Cấu hình BAUD, CFG, IER qua SPI; phát 16 ký tự; nhận 16 ký tự, đọc theo `irq` | Dữ liệu đúng hai chiều | P1 | **Test `SPI-24`** |
| SPI-25 | 11 | Đọc và ghi luân phiên ngẫu nhiên | 1 000 khung, địa chỉ, rw, cmd_err, điểm huỷ ngẫu nhiên | Scoreboard khớp | P2 | **Test `SPI-25`** |

---

## 6. Mục tiêu độ phủ

| Loại | Mục tiêu | Cách đo |
|---|---|---|
| Statement, branch (RTL) | ≥ 90 % mỗi module (yêu cầu cổng G3); tính cả `spi2apb_*` khi có hồi quy SPI | `make regress COV=1` + `make cov` |
| FSM state và transition | 100 % trạng thái của `uart_tx_ctrl`, `uart_rx_ctrl`, `spi2apb_ctrl` | Questa FSM coverage |
| Covergroup chức năng | Dạng khung × tốc độ (24 × 10); dạng khung × δ (24 × 3); mã lỗi E1–E5 × thanh ghi; nguồn irq × IER; `pstrb` × thanh ghi | `coverage.sv` |
| Covergroup SPI (mới) | rw × a[3:0] (32); `cmd_err`; điểm huỷ khung ∈ {<8, 8–47, ≥48}; `pslverr` × E-code | thêm vào `coverage.sv` |

Kết quả đo trên Questa Starter 2025.2 (17/12/2026) nằm trong [do_phu_va_cai_loi.md](do_phu_va_cai_loi.md) mục 1. Covergroup chức năng không đo được trên bản Starter vì thiếu license `svverification`.

---

## 7. Độ nhạy của testbench (cài lỗi vào RTL)

Mọi test mới PASS trên RTL hiện tại. Để chắc rằng test không "dễ dãi", mỗi lỗi dưới đây được cài vào một bản sao RTL (RTL thật không đổi) và chạy test nhắm vào lỗi đó. Bản sao không cài lỗi (đối chứng) PASS mọi test đích.

| # | Lỗi cài vào | Test bắt được | Thông báo |
|---|---|---|---|
| M1 | MISO không che bằng chân `cs_n` thô | SPI-14, SPI-11 | `ap_miso_idle_at_cs_rise` |
| M2 | Lệnh ghi SPI chạy ở bit 47 thay vì 48 | SPI-08, SPI-09 | lệnh ghi huỷ sau 47 bit đã có tác dụng |
| M3 | `cmd_err` không chặn lệnh ghi | SPI-05, SPI-25 | lệnh ghi IER có cmd_err đã có tác dụng |
| M4 | E1 bỏ kiểm tra căn word | ERR-03 | đọc 0x005: pslverr = 0, kỳ vọng 1 |
| M5 | Bộ chia bỏ phần lẻ `div_frac` | TX-05, RST-07 | bit 0 dài 10 416 chu kỳ, đặc tả 10 417 |
| M6 | `soft_rst` + `start_tx` khi đang phát báo E3 | ERR-07, RST-06 | pslverr = 1, kỳ vọng 0 |
| M7 | E4 cả khi `rx_done` = 1 | ERR-10 | pslverr = 1, kỳ vọng 0 |
| M8 | Đọc RXDATA đúng chu kỳ khung mới xong: khung mất, không overrun | RX-09 | khung hai bị mất mà không có overrun |
| M9 | FSM SPI quay về CMD sau bit 56 thay vì DONE | SPI-20 (bản 136 sườn) | bit thừa sau bit 56 đã tạo lệnh đọc RXDATA |
| M10 | Offset 0x1C coi là hợp lệ | P2.1, D2.01, SPI-04 | pslverr = 0 tại 0x1C |
| M11 | Bộ thu về IDLE ở cuối stop bit cuối thay vì giữa bit | RX-20 (δ = +2 %), RX-02, D4.04–07 | `frame_err = 1, kỳ vọng 0`; D4.01–03, P4.1 không bắt được |
| M12 | Bộ phát không xoá bộ đếm tick khi bắt đầu khung | TX-20, TX-05 | sườn ở 102 chu kỳ sau start, không phải bội số của L = 109 |

Ghi chú: ban đầu SPI-20 chỉ gửi 64 sườn nên không bắt được M9, vì bộ đếm bit 6 bit chưa tràn. SPI-20 đã được tăng lên 136 sườn.

M1–M12 được chạy trên Questa 10.7c, rồi được dựng lại và chạy lại trên Questa Starter 2025.2 ngày 17/12/2026: cả 22 lần chạy test đích ở bảng trên đều FAIL đúng chỗ. Trên bản Starter còn có thêm 12 lỗi m1–m12: m1–m9 và m12 chạy cả bộ `doi` lên từng bản lỗi, m10–m11 dùng để kiểm assertion của đội. Bảng và test đầu tiên bắt được mỗi lỗi nằm trong [do_phu_va_cai_loi.md](do_phu_va_cai_loi.md) mục 2.

## 8. Câu hỏi cần chốt với đặc tả

| # | Vấn đề | Hiện trạng |
|---|---|---|
| Q1 | E3 khi ghi TXDATA với `pstrb[0]` = 0 lúc `tx_done` = 0 | **Đã chốt** theo diễn giải SI-04 của khung giảng viên (`reg_model.sv`): E3 cho TXDATA chỉ khi `pstrb[0]` = 1. RTL và `README.md` đều theo cách hiểu này |
| Q2 | Hơn 56 sườn SCLK trong một lần `cs_n` = 0 | Đặc tả viết "khung cố định 56 bit … trong một lần `spi_cs_n` = 0". SPI-20 kiểm theo cách hiểu: bit thừa không tạo giao dịch thứ hai |
| Q3 | Bật `rx_dis` khi đang thu | Đặc tả coi đó là E4 (ghi CFG lane 0 khi `rx_busy` = 1). Kiểm lại RX-15 theo đúng cách hiểu này |

---

## 9. Testbench và cách chạy

Mỗi mục **Thiếu** hoặc **Một phần** có một test cùng tên với mã mục. Mục **Có** chạy bằng các test P, D đã ghi trong bảng.

| Suite | Top | Danh sách tệp | Test |
|---|---|---|---|
| `public` | `tb_top` | `files.f` | 20 test P của giảng viên |
| `doi` | `tb_top` | `files_doi.f` | 39 test D |
| `plan` | `tb_top` | `files_plan.f` | REG-04, REG-06, REG-19, ERR-03, ERR-07, ERR-10, ERR-12, IRQ-05, IRQ-06, RST-05, RST-06, RST-07, TX-05, TX-06, TX-10, TX-12, TX-20, RX-04, RX-09, RX-20, SYS-03 |
| `plan_p3` | `tb_top` | `files_plan.f` | RX-02 (±3 %, ngoài yêu cầu ±2 %), RX-19 (RX ở 3 tốc độ cộng điểm) |
| `spi` | `tb_tt_top` | `files_spi.f` | SPI-01 … SPI-25 |

`files_plan.f` biên dịch được cả test P, D và test plan, nên một lần biên dịch chạy được mọi mã ở trên trừ SPI.

Tệp của testbench:
- `dv/tb/plan/t_plan.sv`: thân các test plan.
- `dv/tb/tests_pkg_plan.sv`: bản sao `tests_pkg` có thêm test D và test plan.
- `dv/tb/spi/`: `tt_if.sv` (chân wrapper), `spi_master.sv` (class `SpiMaster`), `tt_checker.sv` (assertion chân), `tb_tt_top.sv`, `tests_pkg_spi.sv`, `t_spi.sv`.

Testbench SPI là hộp đen: chỉ chạm chân của `tt_um_hust_apb_uart`. Thời điểm giao dịch APB được suy ra từ tác dụng quan sát được trên chân, cụ thể là `irq` khi ghi IER và `rx_done` khi đọc RXDATA.

Chạy (Questa 10.7c ở máy này cần `-novopt`, truyền qua `VSIM_SUPP`, không sửa `Makefile`):

```bash
cp -r dv/tb dv/suites dv/files_*.f apb-uart-sinh-vien/public-tests/
cd apb-uart-sinh-vien/public-tests
V='VSIM_SUPP=-novopt -suppress 2685,2718,12110'
make regress SUITE=plan    FILES_F=files_plan.f "$V" SEEDS="1 7 2026"
make regress SUITE=spi     FILES_F=files_spi.f TOP=tb_tt_top RTL="$(echo ../../rtl/*.v)" "$V" SEEDS="1 7 2026"
make regress SUITE=plan_p3 FILES_F=files_plan.f "$V"
make sim TEST=SPI-07 FILES_F=files_spi.f TOP=tb_tt_top RTL="$(echo ../../rtl/*.v)" "$V"     # một test
```

Trên Questa Starter 2025.2 (Windows) không cần `VSIM_SUPP`. Chạy từ PowerShell, mỗi lúc một vsim:

```powershell
make regress SUITE=doi     FILES_F=files_doi.f  "TOP=tb_top doi_top" "SEEDS=1 7 2026"
make regress SUITE=plan    FILES_F=files_plan.f "TOP=tb_top doi_top" "SEEDS=1 7 2026"
make regress SUITE=plan_p3 FILES_F=files_plan.f "TOP=tb_top doi_top"
```

`doi_top` gắn `doi_checker` (9 assertion của đội, xem [assertions.md](assertions.md)) vào `tb_top` bằng `bind`. Bỏ `doi_top` thì test vẫn chạy, chỉ thiếu các assertion đó. Suite `spi` cần cả 16 tệp RTL, kể cả `spi2apb*` và `tt_um_*`, truyền qua biến `RTL`. Kết quả từng test ở [ket_qua_mo_phong.md](ket_qua_mo_phong.md).
