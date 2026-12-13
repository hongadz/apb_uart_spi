# Kết quả PPA — `tt_um_hust_apb_uart`

PPA (Power, Performance, Area) của wrapper Tiny Tapeout sau khi harden bằng LibreLane 3.0.17.
Công nghệ sky130, thư viện `sky130_fd_sc_hd`, ô 1×1, clock mục tiêu 25 MHz (40 ns).
Mọi số liệu lấy từ lần chạy ngày 13/12/2026, sau P&R và trích ký sinh (SPEF), trừ khi ghi khác.

## Tóm tắt

| | Giá trị |
|---|---|
| **Power** | 0.42 mW (tt, 25 °C, 1.80 V, ở 25 MHz) |
| **Performance** | Đạt 25 MHz ở cả 9 corner. Setup slack nhỏ nhất +22.68 ns, hold slack nhỏ nhất +0.105 ns |
| **Area** | Die 17 955 µm² (161.00 × 111.52 µm). Cell 13 519 µm², mật độ 82% |

## Power

Báo cáo `report_power` của OpenSTA ở corner `nom`. Hệ số chuyển mạch (switching activity) là giá trị mặc định của công cụ, không lấy từ mô phỏng, nên đây là số ước lượng.

| Corner | Internal | Switching | Leakage | **Tổng** |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | 253.2 µW | 72.1 µW | 9.46 µW | **334.7 µW** |
| tt, 25 °C, 1.80 V | 323.2 µW | 93.3 µW | 0.009 µW | **416.6 µW** |
| ff, −40 °C, 1.95 V | 373.3 µW | 111.7 µW | 0.018 µW | **485.1 µW** |

Phân bổ ở corner tt:

| Nhóm | Công suất | Tỉ lệ |
|---|---|---|
| Flip-flop (sequential) | 230.8 µW | 55.4% |
| Cây clock | 154.8 µW | 37.2% |
| Logic tổ hợp | 31.0 µW | 7.4% |

- Hơn 90% công suất nằm ở flip-flop và cây clock, vì 215 flip-flop đều nhận clock 25 MHz ở mọi chu kỳ. Clock gating sẽ là cách giảm công suất hiệu quả nhất.
- Leakage chỉ đáng kể ở 100 °C (9.5 µW, khoảng 3%).
- IR drop: trung bình 8.5 µV, xấu nhất 31.4 µV, không đáng kể so với 1.8 V.

## Performance

### Slack theo corner (clock 40 ns)

| Corner | Setup WNS | Setup slack reg→reg | Hold slack | Skew (setup) |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | +22.68 ns | +29.29 ns | +0.88 ns | 0.33 ns |
| tt, 25 °C, 1.80 V | +23.19 ns | +34.69 ns | +0.32 ns | 0.30 ns |
| ff, −40 °C, 1.95 V | +23.38 ns | +36.73 ns | +0.105 ns | 0.28 ns |

Bảng trên lấy corner `max_*` cho setup và `min_*` cho hold. Bảng đủ 9 corner ở [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt).

- **Đường setup xấu nhất** là đường tổ hợp từ chân vào sang chân ra, `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Logic trên đường chỉ trễ 1.07 ns. Slack thấp hơn các đường khác vì SDC trừ đi 8 ns delay ngoài ở đầu vào và 8 ns ở đầu ra.
- **Hold** sát nhất ở corner ff (+0.105 ns). Resizer đã chèn 234 buffer để sửa hold; trước layout có 5 vi phạm hold, xấu nhất −0.021 ns.
- Không có vi phạm max slew và max cap. Có 15 vi phạm max fanout, đều ở buffer lá của cây clock (fanout 11–13, giới hạn 10).

### Tần số tối đa ước lượng

Tính từ setup slack của đường reg→reg: chu kỳ tối thiểu ≈ 40 ns − slack. Đây là ước lượng; chưa chạy lại flow ở tần số cao hơn, mà khi chạy lại thì cây clock và buffer sẽ khác.

| Corner | Chu kỳ tối thiểu | Fmax ước lượng |
|---|---|---|
| ss, 100 °C, 1.60 V | ~10.7 ns | **~93 MHz** |
| tt, 25 °C, 1.80 V | ~5.3 ns | ~190 MHz |
| ff, −40 °C, 1.95 V | ~3.2 ns | ~310 MHz |

Ở 25 MHz thiết kế còn dư khoảng 3.7 lần so với corner xấu nhất. Tốc độ baud tối đa là f<sub>clk</sub>/16 (16 mẫu mỗi bit), tức 1.5625 Mbaud ở 25 MHz.

## Area

### Kích thước

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² (1 ô Tiny Tapeout) |
| Core | 16 493 µm² |
| Diện tích cell (không tính filler) | 13 519 µm² |
| Mật độ (utilization) | 82.0% |
| Chiều dài dây sau route | 28 107 µm |

### Sau tổng hợp và sau P&R

| | Sau tổng hợp (Yosys) | Sau P&R |
|---|---|---|
| Số cell | 840 | 1 411 (thêm 225 tap, 990 filler) |
| Diện tích cell | 11 166 µm² | 13 519 µm² (+21%) |
| Gate equivalent (NAND2_1 = 3.7536 µm²) | ~2 975 GE | ~3 527 GE (không tính tap) |
| Flip-flop | 215 (200 `dfrtp_2`, 15 `dfstp_2`) | 215 |

Diện tích tăng 21% sau P&R vì thêm buffer sửa timing/hold, cây clock và tap cell.

### Phân bổ diện tích sau P&R

| Loại cell | Số lượng | Diện tích (µm²) | Tỉ lệ |
|---|---|---|---|
| Flip-flop | 215 | 5 649.2 | 41.8% |
| Logic tổ hợp | 595 | 5 401.4 | 40.0% |
| Buffer sửa timing (gồm 234 buffer hold) | 308 | 1 556.5 | 11.5% |
| Buffer và inverter cây clock | 38 | 509.2 | 3.8% |
| Tap cell | 225 | 281.5 | 2.1% |
| Buffer và inverter khác | 30 | 121.4 | 0.9% |
| **Tổng** | **1 411** | **13 519.2** | **100%** |

Khi chỉ tổng hợp riêng `apb_uart` (xem [../syn/out/stat.txt](../syn/out/stat.txt)), diện tích là 6 297 µm². Phần còn lại của 11 166 µm² là cầu `spi2apb` và wrapper TT.

## Nguồn số liệu

| Số liệu | File |
|---|---|
| Mọi chỉ số | [reports/metrics.csv](reports/metrics.csv) |
| Công suất | [reports/power_nom_tt.rpt](reports/power_nom_tt.rpt); ss và ff nằm trong `tt_um_hust_apb_uart/runs/wokwi/56-openroad-stapostpnr/<corner>/power.rpt` |
| Timing | [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt), [reports/setup_max_ss.rpt](reports/setup_max_ss.rpt), [reports/hold_min_ff.rpt](reports/hold_min_ff.rpt) |
| Diện tích sau tổng hợp | [reports/yosys_stat.rpt](reports/yosys_stat.rpt) |
