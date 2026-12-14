# Kết quả PPA — `tt_um_hust_apb_uart`

PPA (Power, Performance, Area) của wrapper Tiny Tapeout sau khi harden bằng LibreLane 3.0.17.
Công nghệ sky130, thư viện `sky130_fd_sc_hd`, ô 1×1, clock mục tiêu 25 MHz (40 ns).
Mọi số liệu lấy từ lần chạy ngày 14/12/2026 với RTL đã tối ưu diện tích, sau P&R và trích ký sinh (SPEF), trừ khi ghi khác.
Cột "Trước" là lần chạy ngày 13/12/2026 với RTL trước khi tối ưu (commit `d17206f`).

## Tóm tắt

| | Giá trị | Trước |
|---|---|---|
| **Power** | 0.50 mW (tt, 25 °C, 1.80 V, ở 25 MHz) | 0.42 mW |
| **Performance** | Đạt 25 MHz ở cả 9 corner. Setup slack nhỏ nhất +22.62 ns, hold slack nhỏ nhất +0.107 ns | +22.68 ns / +0.105 ns |
| **Area** | Die 17 955 µm² (161.00 × 111.52 µm). Cell **11 676 µm²**, mật độ **70.8%** | 13 519 µm², 82.0% |

## Tối ưu diện tích so với lần chạy trước

| | Trước | Sau | Thay đổi |
|---|---|---|---|
| Diện tích sau tổng hợp | 11 166 µm² | 9 194 µm² | −17.7% |
| Flip-flop | 215 | 161 | −54 |
| Diện tích cell sau P&R | 13 519 µm² | 11 676 µm² | −13.6% |
| Mật độ | 82.0% | 70.8% | |
| Chiều dài dây | 28 107 µm | 23 147 µm | −17.6% |

Thay đổi RTL (chức năng ở mọi chân giữ nguyên từng chu kỳ):

- `spi2apb`: một thanh ghi dịch 32 bit dùng chung cho MOSI, MISO và `pwdata` (trước là 3 thanh ghi 32 bit); pha khung suy ra từ `bit_cnt`; trạng thái APB master chính là `{psel, penable}`.
- `uart_tx_dp`: bỏ thanh ghi dịch và flip-flop parity, chọn bit thẳng từ TXDATA (TXDATA, CFG không đổi khi đang phát).
- `uart_tx_ctrl`, `uart_rx_ctrl`: giữ mã trạng thái nhị phân 3 bit thay vì one-hot.
- `uart_regs`: bỏ cổng `rd_en` thừa trên `rdata`.

Diện tích tiết kiệm được ở flip-flop và logic tổ hợp bị bù lại một phần bởi cây clock: CTS lần này dựng cây lớn hơn (58 buffer, 1 114 µm², so với 38 cell, 509 µm²), nên diện tích sau P&R giảm ít hơn sau tổng hợp, và công suất ước lượng tăng.

## Power

Báo cáo `report_power` của OpenSTA ở corner `nom`. Hệ số chuyển mạch (switching activity) là giá trị mặc định của công cụ, không lấy từ mô phỏng, nên đây là số ước lượng.

| Corner | Internal | Switching | Leakage | **Tổng** |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | 310.9 µW | 82.1 µW | 7.90 µW | **400.9 µW** |
| tt, 25 °C, 1.80 V | 390.2 µW | 105.7 µW | 0.009 µW | **495.9 µW** |
| ff, −40 °C, 1.95 V | 449.0 µW | 125.9 µW | 0.019 µW | **574.9 µW** |

Phân bổ ở corner tt:

| Nhóm | Công suất | Tỉ lệ | Trước |
|---|---|---|---|
| Flip-flop (sequential) | 185.0 µW | 37.3% | 230.8 µW |
| Cây clock | 263.4 µW | 53.1% | 154.8 µW |
| Logic tổ hợp | 47.5 µW | 9.6% | 31.0 µW |

- Công suất flip-flop giảm 20% nhờ bớt 54 flip-flop, nhưng cây clock tăng 70% vì CTS dùng 33 `clkbuf_16` (trước là 5). Tổng vì thế tăng từ 0.42 lên 0.50 mW.
- Hơn 90% công suất vẫn nằm ở flip-flop và cây clock. Clock gating sẽ là cách giảm công suất hiệu quả nhất.
- Leakage chỉ đáng kể ở 100 °C (7.9 µW, khoảng 2%).
- IR drop: trung bình 10.3 µV, xấu nhất 34.3 µV, không đáng kể so với 1.8 V.

## Performance

### Slack theo corner (clock 40 ns)

| Corner | Setup WNS | Setup slack reg→reg | Hold slack | Skew (setup) |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | +22.62 ns | +28.58 ns | +0.86 ns | 0.32 ns |
| tt, 25 °C, 1.80 V | +23.16 ns | +34.48 ns | +0.31 ns | 0.29 ns |
| ff, −40 °C, 1.95 V | +23.36 ns | +36.71 ns | +0.107 ns | 0.28 ns |

Bảng trên lấy corner `max_*` cho setup và `min_*` cho hold. Bảng đủ 9 corner ở [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt).

- **Đường setup xấu nhất** vẫn là đường tổ hợp từ chân vào sang chân ra, `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Slack thấp hơn các đường khác vì SDC trừ đi 8 ns delay ngoài ở đầu vào và 8 ns ở đầu ra.
- **Hold** sát nhất ở corner ff (+0.107 ns). Resizer chèn 153 buffer để sửa hold (trước là 234); trước layout có 6 vi phạm hold, xấu nhất −0.021 ns.
- Không có vi phạm max slew và max cap. Còn 1 vi phạm max fanout ở gốc cây clock `clkbuf_0_clk` (fanout 16, giới hạn 10); trước có 15 vi phạm ở các buffer lá của cây clock. Đây không phải tiêu chí loại của Tiny Tapeout.

### Tần số tối đa ước lượng

Tính từ setup slack của đường reg→reg: chu kỳ tối thiểu ≈ 40 ns − slack. Đây là ước lượng; chưa chạy lại flow ở tần số cao hơn, mà khi chạy lại thì cây clock và buffer sẽ khác.

| Corner | Chu kỳ tối thiểu | Fmax ước lượng |
|---|---|---|
| ss, 100 °C, 1.60 V | ~11.4 ns | **~88 MHz** |
| tt, 25 °C, 1.80 V | ~5.5 ns | ~181 MHz |
| ff, −40 °C, 1.95 V | ~3.3 ns | ~304 MHz |

Ở 25 MHz thiết kế còn dư khoảng 3.5 lần so với corner xấu nhất. Tốc độ baud tối đa là f<sub>clk</sub>/16 (16 mẫu mỗi bit), tức 1.5625 Mbaud ở 25 MHz.

## Area

### Kích thước

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² (1 ô Tiny Tapeout) |
| Core | 16 493 µm² |
| Diện tích cell (không tính filler) | 11 676 µm² |
| Mật độ (utilization) | 70.8% |
| Chiều dài dây sau route | 23 147 µm |

### Sau tổng hợp và sau P&R

| | Sau tổng hợp (Yosys) | Sau P&R |
|---|---|---|
| Số cell | 750 | 1 244 (thêm 225 tap, 1 495 filler) |
| Diện tích cell | 9 194 µm² | 11 676 µm² (+27%) |
| Gate equivalent (NAND2_1 = 3.7536 µm²) | ~2 449 GE | ~3 036 GE (không tính tap) |
| Flip-flop | 161 (117 `dfrtp_2`, 12 `dfstp_2`, 32 `dfxtp_2`) | 161 |

Diện tích tăng 27% sau P&R vì thêm buffer sửa timing/hold, cây clock và tap cell. 32 `dfxtp_2` (không reset) là thanh ghi dịch của cầu SPI.

### Phân bổ diện tích sau P&R

| Loại cell | Số lượng | Diện tích (µm²) | Tỉ lệ | Trước (µm²) |
|---|---|---|---|---|
| Flip-flop | 161 | 4 070.2 | 34.9% | 5 649.2 |
| Logic tổ hợp | 565 | 5 043.6 | 43.2% | 5 401.4 |
| Buffer sửa timing (gồm 153 buffer hold) | 211 | 1 068.5 | 9.2% | 1 556.5 |
| Buffer cây clock | 58 | 1 113.6 | 9.5% | 509.2 |
| Tap cell | 225 | 281.5 | 2.4% | 281.5 |
| Buffer và inverter khác | 24 | 98.8 | 0.8% | 121.4 |
| **Tổng** | **1 244** | **11 676.2** | **100%** | **13 519.2** |

Số trong [../syn/out/stat.txt](../syn/out/stat.txt) (6 297 µm², chỉ `apb_uart`) là của RTL trước khi tối ưu; thư mục `syn/` chưa được chạy lại.

## Nguồn số liệu

| Số liệu | File |
|---|---|
| Mọi chỉ số | [reports/metrics.csv](reports/metrics.csv) |
| Công suất | [reports/power_nom_tt.rpt](reports/power_nom_tt.rpt); ss và ff nằm trong `runs/wokwi/56-openroad-stapostpnr/<corner>/power.rpt` của lần chạy |
| Timing | [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt), [reports/setup_max_ss.rpt](reports/setup_max_ss.rpt), [reports/hold_min_ff.rpt](reports/hold_min_ff.rpt) |
| Diện tích sau tổng hợp | [reports/yosys_stat.rpt](reports/yosys_stat.rpt) |
| Phân bổ diện tích sau P&R | đếm cell theo tên instance trong [out/def/tt_um_hust_apb_uart.def](out/def/tt_um_hust_apb_uart.def), diện tích cell lấy từ `.lib` tt |
