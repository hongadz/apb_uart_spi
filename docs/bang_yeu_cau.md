# Bảng yêu cầu kiểm được — `apb_uart` (bước 1)

Sản phẩm bước 1 của `apb-uart-sinh-vien/HD-testplan-testbench.html`: bảng yêu cầu cho các mục 2, 4, 5, 6, 7 của đặc tả. Mỗi yêu cầu là một dòng, gồm mục đặc tả, điều kiện ban đầu, kích thích, tín hiệu quan sát ở cổng, giá trị kỳ vọng và thời điểm kiểm.

Nguồn: `docs/testplan.md` (mục 1–4), `docs/register_map.md`, mục "Cách hiểu đặc tả" trong `README.md`, và quy ước SI-xx trong `reg_model.sv` của giảng viên. Bảng này không chép nguyên văn đặc tả. Mã ID trùng với mã mục kiểm trong testplan, nên cột **Test** cũng là bảng truy vết của bước 2.

Quy ước:
- **Quan sát:** testbench chỉ thấy 16 cổng của bảng mục 2. Trạng thái bên trong DUT được đọc qua thanh ghi bằng APB (`STAT`, `RXDATA`, `CFG`, …), hoặc xem trên chân `tx`, `rts_n`, `irq`.
- **Thời điểm:** T là chu kỳ `pclk` (40 ns). "Pha truy cập" là chu kỳ có `psel` = `penable` = 1. L = 16·div_int + div_frac là số chu kỳ của một bit.
- **Test:** `Px.y` là test của giảng viên. `Dx.yy` là bộ `doi`. Tên dạng `REG-04` là bộ `plan`. `ap_*` là assertion, chạy suốt mọi test (xem `docs/assertions.md`).

81 dòng, chia theo nhóm: thanh ghi và APB 16 dòng, lỗi `pslverr` 13, ngắt 6, reset 7, bộ phát 16, bộ thu 20, tích hợp 3.

## 1. Thanh ghi và giao tiếp APB (mục 2, 4, 5.1)

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| REG-01 | 2 | Mô phỏng vừa bắt đầu | `presetn` = 0 trong 5 chu kỳ rồi thả | `tx`, `rts_n`, `irq`, `pslverr`, `pready` | `tx`=1, `rts_n`=1, `irq`=0, `pslverr`=0, `pready`=1 | Suốt thời gian reset và tại sườn lên của `presetn` | P1.1, `ap_reset_outputs`, `ap_outputs_in_reset` |
| REG-02 | 4 | Ngay sau reset | Đọc 7 địa chỉ 0x00–0x18 | `prdata` | TXDATA=0, RXDATA=0, CFG=0, CTRL=0, STAT=0x1, BAUD=0x900D, IER=0 | Pha truy cập của từng lệnh đọc | P1.2, D1.01 |
| REG-03 | 5.1 | Bất kỳ | Mọi giao dịch APB | `pready` | Luôn bằng 1, không wait state | Mọi sườn `pclk`, kể cả trong reset | `ap_pready_const` |
| REG-04 | 5.1 | Rảnh | Kéo dài pha setup, xen chu kỳ idle | Đọc lại thanh ghi; `pslverr` | Thanh ghi chỉ đổi ở cuối pha truy cập; `pslverr`=0 ngoài pha truy cập | Từng chu kỳ của pha setup và pha truy cập | REG-04, `ap_pslverr_only_access` |
| REG-05 | 5.1 | Rảnh | Ghi rồi đọc liền nhau, không chèn idle | `prdata` | Đọc thấy giá trị vừa ghi | Pha truy cập của lệnh đọc liền sau | D1.01 |
| REG-06 | 5.1 | Có `rx_done`=1 | Lái `penable`, `pwrite`, `paddr`, `pwdata` khi `psel`=0 | Đọc lại thanh ghi, STAT | Không thanh ghi nào đổi, cờ RX giữ nguyên | Lần đọc sau chuỗi kích thích | REG-06 |
| REG-10 | 4, 5.1 | Rảnh | Ghi giá trị ngẫu nhiên vào TXDATA, CFG, BAUD, IER | `prdata` | Khớp RegModel; bit rfu đọc bằng 0 | Pha truy cập của lệnh đọc lại | P1.3, D1.02, `ap_rfu_read_zero` |
| REG-11 | 5.1 | Rảnh | 16 tổ hợp `pstrb` × mỗi thanh ghi RW | `prdata` | Chỉ byte được chọn thay đổi | Lệnh đọc lại sau mỗi lần ghi | D1.02 |
| REG-12 | 5.1 | Rảnh | Ghi 0xFFFF_FFFF với `pstrb`=0000 | `prdata`, `pslverr` | Không đổi, không lỗi | Pha truy cập của lệnh ghi và lệnh đọc lại | P1.3 |
| REG-13 | 4 | Rảnh | Ghi 1 vào mọi bit rfu | `prdata`; chức năng UART | Bit rfu đọc bằng 0, chức năng không đổi | Lệnh đọc lại | D1.02, `ap_rfu_read_zero` |
| REG-14 | 4.4 | Bất kỳ | Ghi CTRL rồi đọc | `prdata` | 0 | Pha truy cập của lệnh đọc | P1.2, D1.04, `ap_rfu_read_zero` |
| REG-15 | 4.4 | Rảnh | Ma trận `pstrb` × giá trị bit của CTRL | `tx`, STAT | `start_tx` cần `pstrb[0]`, `soft_rst` cần `pstrb[1]`; bit khác không tác dụng | Sau lệnh ghi, theo dõi `tx` và đọc STAT | D1.04 |
| REG-16 | 4.2 | Rảnh | Ghi CFG.tx_dis, CFG.rx_dis | STAT[4], STAT[5] | Bằng bit tương ứng của CFG | Lệnh đọc STAT sau lệnh ghi | D3.09, D4.11 |
| REG-17 | 4.1 | CFG có N = 5, 6, 7 bit | Nhận một khung | RXDATA | Bit [7:N] = 0 | Lệnh đọc RXDATA sau `rx_done` | P4.1, D4.01–07 |
| REG-18 | 4.5 | Có cờ RX | Đọc STAT nhiều lần | STAT | Cờ giữ nguyên | Từng lệnh đọc | P4.5 |
| REG-19 | 4.3 | Rảnh | BAUD = 0xFFFF, phát một khung | Độ rộng bit trên `tx` | 16·4095 + 15 chu kỳ | Từng sườn trên `tx` | REG-19 |

## 2. Lỗi `pslverr` E1–E5 (mục 5.2)

Một lệnh ghi bị báo `pslverr` thì không thanh ghi nào được thay đổi. Mỗi dòng dưới đây kiểm cả điều này.

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| ERR-01 | 5.2 E1 | Rảnh | Đọc và ghi 0x1C, 0x20, 0x800, 0xFFC | `pslverr`, `prdata`, đọc lại thanh ghi | `pslverr`=1, đọc trả 0, không thanh ghi nào đổi | Pha truy cập | P2.1, D2.01, `ap_e1_bad_addr` |
| ERR-02 | 5.2 E1 | Rảnh | Đọc và ghi 0x01, 0x02, 0x03, 0x06, 0x13 | Như ERR-01 | Như ERR-01 | Pha truy cập | P2.1, D2.01, `ap_e1_bad_addr` |
| ERR-03 | 5.2 E1 | Có `rx_done`=1 | Đọc 0x05 | `pslverr`, STAT | Lỗi E1; cờ RX **không** bị xoá | Pha truy cập; lệnh đọc STAT liền sau | ERR-03 |
| ERR-04 | 5.2 E2 | Có cờ RX | Ghi RXDATA, STAT với mọi `pstrb` | `pslverr`, RXDATA, STAT | `pslverr`=1, dữ liệu và cờ giữ nguyên | Pha truy cập; lệnh đọc lại | D2.01, `ap_e2_write_ro` |
| ERR-05 | 5.2 E3 | Đang phát (`tx_done`=0) | Ghi TXDATA với các `pstrb` | `pslverr`, TXDATA, `tx` | Lỗi khi `pstrb[0]`=1; TXDATA giữ cũ; chỉ một khung ra `tx` | Pha truy cập; hết khung | P2.2, D2.02 |
| ERR-06 | 5.2 E3 | Đang phát | Ghi CTRL `start_tx` theo ma trận `pstrb[0]` × `pwdata[0]` | `pslverr` | Chỉ lỗi khi cả hai bằng 1 | Pha truy cập | P2.2, D2.02 |
| ERR-07 | 5.2 E3, 6.5 | Đang phát | Ghi CTRL = 0x101 | `pslverr`, `tx` | Không lỗi, reset mềm thực hiện, `tx`=1 sau ≤ 2 chu kỳ, không có khung mới | Pha truy cập; 2 chu kỳ sau | D2.02, D6.05, ERR-07, `ap_soft_rst_no_err` |
| ERR-08 | 5.2 E4 | Đang phát | Ghi CFG lane 0; BAUD lane 0, 1 | `pslverr`, đọc lại | Lỗi; lane khác không lỗi | Pha truy cập | D2.02 |
| ERR-09 | 5.2 E4 | Đang thu (`rx_busy`=1) | Như ERR-08 | Như ERR-08 | Như ERR-08 | Pha truy cập | D2.03 |
| ERR-10 | 5.2 E4 | `rx_done`=1, `rx_busy`=0 | Ghi CFG và BAUD | `pslverr` | **Không** lỗi | Pha truy cập | ERR-10 |
| ERR-11 | 5.2 E5 | Rảnh | Ghi BAUD 0x0000, 0xF000; ghi lane 0 = 0 khi div_int[11:8] = 0 | `pslverr`, BAUD | Lỗi, BAUD giữ nguyên | Pha truy cập; lệnh đọc lại | P2.3, D2.04, `ap_e5_div_zero` |
| ERR-12 | 5.2 | Đang phát | Ghi BAUD = 0 (E4 và E5 cùng lúc) | `pslverr` | Một xung `pslverr`, không thanh ghi nào đổi | Pha truy cập | D2.02, ERR-12 |
| ERR-13 | 5.2 | Mọi trạng thái | Đọc 7 thanh ghi | `pslverr` | 0 | Pha truy cập | D1.01, `ap_read_ok_no_err` |

## 3. Ngắt `irq` (mục 7)

`irq = (tx_done_ie & tx_done) | (rx_done_ie & rx_done) | (err_ie & (parity_err | frame_err | overrun))`. `irq` phản ánh thay đổi của vế phải trong tối đa 2 chu kỳ `pclk`.

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| IRQ-01 | 7 | Rảnh | Bật `tx_done_ie`, `start_tx`, chờ hết khung | `irq` | 1 → 0 → 1 | ≤ 2 chu kỳ sau mỗi lần `tx_done` đổi | P6.1 |
| IRQ-02 | 7 | IER = `rx_done_ie` | Nhận một khung, đọc RXDATA | `irq` | Lên sau `rx_done`, xuống sau khi đọc | ≤ 2 chu kỳ sau mỗi sự kiện | D6.01 |
| IRQ-03 | 7 | IER = `err_ie` | Lần lượt gây lỗi parity, frame, overrun | `irq` | 1 với từng nguồn; về 0 sau khi đọc RXDATA | ≤ 2 chu kỳ sau mỗi sự kiện | D6.01 |
| IRQ-04 | 7 | Các nguồn có thể bằng 1 | 8 giá trị IER × các nguồn | `irq` | Đúng bảng chân lý; IER = 0 chặn mọi nguồn | ≤ 2 chu kỳ sau lệnh ghi IER | D6.02, `ap_irq_off` |
| IRQ-05 | 7 | `rx_done`=1 sẵn | Ghi IER = `rx_done_ie` | `irq` | Lên | ≤ 2 chu kỳ sau lệnh ghi IER | P6.1, IRQ-05 |
| IRQ-06 | 7 | IER = 0x7 | Song công 120 ký tự mỗi chiều, 10 % khung lỗi | `irq` | Không X, mỗi mức kéo dài ≥ 1 chu kỳ | Mọi sườn `pclk` | IRQ-06 |

## 4. Reset cứng và reset mềm (mục 2, 4, 6.5)

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| RST-01 | 2, 4 | Đang phát và đang thu | Kéo `presetn` giữa khung | Thanh ghi; `tx`, `rts_n`, `irq` | Thanh ghi về reset; `tx`=1, `rts_n`=1, `irq`=0; không nhận khung rác | Trong reset và các lệnh đọc sau khi thả | D1.03, `ap_outputs_in_reset` |
| RST-02 | 6.5 | Đã ghi CFG, BAUD, IER, TXDATA | Ghi `soft_rst` khi rảnh | Đọc lại thanh ghi | Mọi thanh ghi về reset; lệnh APB hợp lệ từ chu kỳ thứ 3 | Lệnh đọc từ chu kỳ thứ 3 sau lệnh ghi | P6.2 |
| RST-03 | 6.5 | Đang phát, sau 3,5–4,5 bit | Ghi `soft_rst` | `tx`, STAT | `tx`=1 ngay, `tx_done`=1, không còn bit nào ra | Từ chu kỳ sau lệnh ghi tới hết khung dự kiến | P3.4, D6.03 |
| RST-04 | 6.5 | Đang thu, sau 4,5 bit | Ghi `soft_rst` | STAT, khung kế tiếp | `rx_busy`=0, không có `rx_done`; khung sau nhận đúng | Lệnh đọc STAT sau reset mềm | D6.04 |
| RST-05 | 6.5 | Có `rx_done`, `parity_err`, `overrun` | Ghi `soft_rst` | STAT, RXDATA | STAT = 0x1, RXDATA = 0 | Lệnh đọc sau reset mềm | P6.2, RST-05 |
| RST-06 | 5.2, 6.5 | Mọi trạng thái | Ghi CTRL có `pstrb[1]`=1 và bit 8 = 1, mọi `pstrb` | `pslverr` | 0 | Pha truy cập | D6.05, RST-06, `ap_soft_rst_no_err` |
| RST-07 | 4.3, 6.5 | BAUD = 0xB028, đang phát | `soft_rst` hoặc `presetn` ở 3,3 và 4,7 bit, rồi phát 0x55 | Độ rộng bit trên `tx` | Mọi bit của khung sau dài đúng L | Từng sườn của khung sau | RST-07 |

## 5. Bộ phát TX (mục 4.2, 4.3, 6.1, 6.3)

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| TX-01 | 6.1 | 24 dạng khung × 7 tốc độ bắt buộc | Dữ liệu ngẫu nhiên kèm 0x00, 0xFF, 0x55, 0xAA | `tx` | Start, dữ liệu LSB trước, parity, stop đúng; độ rộng bit lệch ≤ ±1 % | Giữa từng bit, đo từ sườn xuống của start bit | P3.1, D3.01–07 |
| TX-02 | 4.3 | 230 400, 460 800, 921 600 baud | Như TX-01 | `tx` | Như TX-01 | Như TX-01 | D3.10 |
| TX-03 | 6.1 | N < 8 | TXDATA = 0xFF với 5N1 | `tx` | Chỉ N bit dữ liệu ra | Giữa từng bit | D3.01–07 |
| TX-04 | 6.1 | Parity chẵn và lẻ | Dữ liệu có số bit 1 từ 0 tới N | Bit parity trên `tx` | Đúng parity | Giữa bit parity | D3.01–07 |
| TX-05 | 4.3 | div_frac = 0, 1, 8, 15; div_int = 1, 2, 13, 4095 | Phát khung | Độ rộng **từng bit** trên `tx` | Mỗi bit dài đúng L = 16·div_int + div_frac chu kỳ; tổng 16 bit liên tiếp đúng | Từng sườn | TX-05 |
| TX-06 | 4.3 | div_int = 1 và 2 | Phát khung | `tx` | Khung đúng | Giữa từng bit | TX-06 |
| TX-07 | 6.3 | Rảnh | `start_tx`, đọc STAT liên tục | STAT.`tx_done` | 0 ngay sau `start_tx`; lên 1 trong [t_end − 2T, t_end + 6T] | Mỗi lệnh đọc STAT | P3.2, D3.08 |
| TX-08 | 6.3 | `cts_n`=1 | `start_tx` | `tx`, STAT | Không có khung, `tx_done`=0; hạ `cts_n` thì phát | Suốt thời gian chờ; sau khi hạ `cts_n` | P3.3, D3.09 |
| TX-09 | 6.3 | Đang phát | `cts_n` lên 1 sau 3,5 bit | `tx` | Khung phát đủ | Tới hết stop bit | P3.3 |
| TX-10 | 6.3 | Phát 40 ký tự | `cts_n` đổi ngẫu nhiên, lệch pha với `pclk`, có xung < 1 chu kỳ | `tx` | Khung đúng, không khung thừa; start bit chỉ khi `cts_n` đã bằng 0 | Sườn xuống của mỗi start bit | TX-10 |
| TX-11 | 4.2 | `tx_dis`=1 | `start_tx` | `tx`, STAT | Bỏ qua, `tx_done` giữ 1, không có khung | Một độ dài khung sau lệnh | D3.09 |
| TX-12 | 4.2, 5.2 | Đang chờ `cts_n` | Ghi CFG.tx_dis | `pslverr`, `tx` | Lỗi E4, khung vẫn chờ | Pha truy cập; khi hạ `cts_n` | TX-12 |
| TX-13 | 6.1 | Rảnh | 10 khung liền, `start_tx` ngay khi `tx_done`=1 | `tx` | Không có khoảng nghỉ thừa ngoài stop bit, không mất khung | Giữa các khung | P7.1, D7.01 |
| TX-14 | 6.1 | Giữa hai khung | Đổi CFG và BAUD | `tx` | Khung sau dùng cấu hình mới | Giữa từng bit của khung sau | D3.01–07, D7.02 |
| TX-15 | 2, 6.1 | Rảnh | Không phát | `tx` | `tx` = 1 ngoài khung, không xung nhiễu | Mọi lúc | UartExtRx (khung thừa), `ap_tx_idle_until_start` |
| TX-20 | 4.3, 6.1 | 115 200 … 921 600 baud; 5N1, 8N1, 8O1, 8E2 | 100 ký tự nạp ngay khi `irq` lên | Mọi sườn trên `tx` | Sườn ở đúng bội số của L tính từ start, kể cả khung thứ 100; stop đủ n·L | Từng sườn | TX-20 |

## 6. Bộ thu RX (mục 4.1, 4.2, 4.5, 6.2, 6.4)

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| RX-01 | 6.2 | 24 dạng × 7 tốc độ | Bên ngoài phát chùm khung, δ ∈ {−2 %, 0, +2 %} | RXDATA, STAT | Dữ liệu đúng, không cờ lỗi | Sau mỗi `rx_done` | P4.1, D4.01–07 |
| RX-02 | 6.2 | 24 dạng khung ở 9 600 và 115 200 baud | δ = ±3 %, mỗi dạng 2 khung liền nhau | RXDATA, STAT | Nhận đúng | Sau mỗi `rx_done` | RX-02 |
| RX-03 | 6.2 | Đường nghỉ | Xung thấp 0,05; 0,20; 0,30; 0,39 bit | STAT | Không tạo khung, STAT = 0x1 | Sau một độ dài khung | P4.2, D4.09 |
| RX-04 | 6.2 | Đang thu | Glitch ở 1/4 bit dữ liệu | RXDATA | Dữ liệu đúng | Sau `rx_done` | RX-04 |
| RX-05 | 6.2 | Parity bật | Tiêm lỗi parity | STAT, RXDATA | `parity_err`=1, `rx_done`=1, dữ liệu vẫn vào RXDATA | Sau `rx_done` | P4.3, D4.10 |
| RX-06 | 6.2 | Mọi dạng khung | Stop 1 = 0; stop 2 = 0; cả hai | STAT, RXDATA | `frame_err`=1, RXDATA đúng | Sau `rx_done` | P4.4, D4.10 |
| RX-07 | 6.2 | Parity bật | Sai parity và sai stop cùng khung | STAT | Cả hai cờ bằng 1 | Sau `rx_done` | D4.10 |
| RX-08 | 6.2 | `rx_done`=1 | Khung thứ hai, không đọc RXDATA | STAT, RXDATA | `overrun`=1, RXDATA giữ khung đầu | Sau khung thứ hai | P5.1, D5.01 |
| RX-09 | 6.2 | Khung sắp xong | Đọc RXDATA trùng sườn `rx_done` (quét ±3 chu kỳ) | STAT, RXDATA | Khung mới được nhận, không báo overrun | Lệnh đọc kế tiếp | RX-09 |
| RX-10 | 4.5 | Có từng loại cờ | Đọc RXDATA | STAT | 4 cờ RX về 0 | Lệnh đọc STAT liền sau (chu kỳ sau) | P4.5 |
| RX-11 | 6.2 | Sau overrun | Đọc RXDATA rồi gửi khung mới | RXDATA, STAT | Nhận bình thường | Sau `rx_done` | P5.1 |
| RX-12 | 4.5, 6.2 | 24 dạng ở 115 200; vài dạng ở 9 600, 2 400 | Một khung | STAT.`rx_busy`, `rx_done` | `rx_busy` lên sau start, xuống ở giữa stop bit cuối | Đọc STAT liên tục quanh start và stop | D4.08 |
| RX-13 | 6.2 | Bên phát nhanh +2 % | Khung liền nhau không nghỉ | RXDATA | Không lỡ start bit của khung sau | Sau mỗi `rx_done` | D4.04–07, RX-20 |
| RX-14 | 4.2, 6.4 | `rx_dis`=1 | Khung trên `rx` | STAT, `rts_n` | Bị bỏ qua, `rts_n`=1, STAT.rx_dis=1 | Sau một độ dài khung | D4.11 |
| RX-15 | 4.2, 5.2 | Đang thu | Ghi CFG.rx_dis | `pslverr`, RXDATA | Lỗi E4, khung vẫn nhận hết | Pha truy cập; sau `rx_done` | D2.03 |
| RX-16 | 6.2 | Rảnh | Giữ `rx` = 0 trong 3 độ dài khung | STAT | Đúng một khung có `frame_err`; không khung giả khi `rx` lên lại | Sau khi `rx` lên lại | D4.12 |
| RX-17 | 2, 6.2 | `rx`=0 | Thả `presetn` | STAT | Không nhận khung rác | Sau một độ dài khung | D1.03 |
| RX-18 | 6.4 | Rảnh | Nhận khung, đọc RXDATA; bật `rx_dis` | `rts_n`, STAT | `rts_n` = `rx_dis` \| `rx_done` | Pha truy cập của mỗi lệnh đọc STAT | P5.2, D5.02, `ap_rts_eq` |
| RX-19 | 4.3, 6.2 | 24 dạng × 230 400, 460 800, 921 600 baud | δ ∈ {−2 %, 0, +2 %}, mỗi dạng 2 khung liền nhau | RXDATA, STAT | Dữ liệu đúng, không cờ lỗi | Sau mỗi `rx_done` | RX-19 |
| RX-20 | 4.3, 6.2 | 115 200 … 921 600 baud × δ ∈ {−2 %, 0, +2 %} | 100 khung liền không nghỉ | RXDATA, STAT | Đủ khung, dữ liệu đúng, không cờ lỗi | Sau mỗi `rx_done` | RX-20 |

## 7. Tích hợp (mục 1, 6)

| ID | Mục | Điều kiện ban đầu | Kích thích | Quan sát | Kỳ vọng | Thời điểm kiểm | Test |
|---|---|---|---|---|---|---|---|
| SYS-01 | 1, 6 | Rảnh | Song công 100 và 1 000 ký tự mỗi chiều; bên ngoài tuân `rts_n` | `tx`, RXDATA | Không mất ký tự, không cờ lỗi | Sau mỗi khung | P7.1, D7.01 |
| SYS-02 | 1, 6 | Rảnh | Song công, cấu hình ngẫu nhiên, 10 % khung lỗi, 4 × 250 ký tự | Scoreboard | Khớp | Sau mỗi khung | D7.02 |
| SYS-03 | 1 | Nối `tx` vào `rx` | 24 dạng khung | RXDATA | Bằng TXDATA | Sau mỗi `rx_done` | SYS-03 |
