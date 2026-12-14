# Kết quả PPA — `tt_um_hust_apb_uart`

PPA (Power, Performance, Area) của wrapper Tiny Tapeout sau khi harden bằng LibreLane 3.0.17.
Công nghệ sky130, thư viện `sky130_fd_sc_hd`, ô 1×1, clock mục tiêu 25 MHz (40 ns).
Mọi số liệu lấy từ lần chạy ngày 14/12/2026 với RTL của nhánh `opt/rtl-area-v2` (commit `8374e8a`), sau P&R và trích ký sinh (SPEF), trừ khi ghi khác.
Cột "Trước" là RTL của `main` (commit `8ac26b7`). Lần này `main` được chạy lại bằng cùng flow, cùng PDK và cùng `config.json`: mọi report và netlist trùng từng byte với bản đã lưu ở `main`, nên hai cột so sánh được trực tiếp.

## Tóm tắt

| | Giá trị | Trước |
|---|---|---|
| **Power** | 0.46 mW (tt, 25 °C, 1.80 V, ở 25 MHz) | 0.50 mW |
| **Performance** | Đạt 25 MHz ở cả 9 corner. Setup slack nhỏ nhất +22.81 ns, hold slack nhỏ nhất +0.106 ns | +22.62 ns / +0.107 ns |
| **Area** | Die 17 955 µm² (161.00 × 111.52 µm). Cell **10 729 µm²**, mật độ **65.1%** | 11 676 µm², 70.8% |

## Tối ưu diện tích so với `main`

| | Trước | Sau | Thay đổi |
|---|---|---|---|
| Diện tích sau tổng hợp | 9 194 µm² | 8 265 µm² | −10.1% |
| Số cell sau tổng hợp | 750 | 671 | −79 |
| Flip-flop | 161 | 146 | −15 |
| Diện tích cell sau P&R | 11 676 µm² | 10 729 µm² | −8.1% |
| Mật độ | 70.8% | 65.1% | |
| Buffer sửa hold | 153 | 132 | −21 |
| Chiều dài dây | 23 147 µm | 22 854 µm | −1.3% |
| Công suất (tt) | 495.9 µW | 462.7 µW | −6.7% |

Thay đổi RTL (chức năng ở mọi chân giữ nguyên từng chu kỳ, kiểm bằng `dv/lockstep/`):

- `spi2apb`: tham số `DATA_W`; wrapper TT dùng thanh ghi dịch 16 bit thay vì 32 bit, vì `uart_regs` chỉ dùng `pwdata[15:0]` và luôn trả `prdata[31:16] = 0`.
- `uart_baud_gen`: đếm lùi, chỉ dò 0 trên 11 bit; bỏ bộ cộng `div_int + carry − 1` và bộ so sánh `>=` 13 bit. Bộ đếm `rem` không reset.
- `uart_rx_dp`: `data`, `perr`, `ferr`, `par_acc` không reset và không xoá khi soft reset (luôn được xoá ở start hợp lệ trước khi dùng).

Số flip-flop giảm 15 chứ không phải 16 (thanh ghi dịch) vì bộ sinh baud thêm 1 flip-flop `first`. Trong 146 flip-flop có 39 flip-flop không reset (`dfxtp`, nhỏ hơn `dfrtp` khoảng 5 µm² mỗi cái): 16 của thanh ghi dịch SPI, 12 của `rem`, 11 của bộ thu.

Cây clock gần như không đổi (65 buffer, 1 166 µm², so với 58 buffer, 1 114 µm²): CTS vẫn dùng 33 `clkbuf_16`. Đây là phần nên tối ưu tiếp bằng cấu hình CTS (xem mục Hướng tối ưu tiếp).

## Power

Báo cáo `report_power` của OpenSTA ở corner `nom`. Hệ số chuyển mạch (switching activity) là giá trị mặc định của công cụ, không lấy từ mô phỏng, nên đây là số ước lượng.

| Corner | Internal | Switching | Leakage | **Tổng** | Trước |
|---|---|---|---|---|---|
| ss, 100 °C, 1.60 V | 289.0 µW | 77.9 µW | 7.12 µW | **374.1 µW** | 400.9 µW |
| tt, 25 °C, 1.80 V | 362.6 µW | 100.2 µW | 0.009 µW | **462.7 µW** | 495.9 µW |
| ff, −40 °C, 1.95 V | 417.7 µW | 119.2 µW | 0.018 µW | **536.9 µW** | 574.9 µW |

Phân bổ ở corner tt:

| Nhóm | Công suất | Tỉ lệ | Trước |
|---|---|---|---|
| Flip-flop (sequential) | 162.9 µW | 35.2% | 185.0 µW |
| Cây clock | 272.9 µW | 59.0% | 263.4 µW |
| Logic tổ hợp | 27.0 µW | 5.8% | 47.5 µW |

- Công suất flip-flop giảm 12% và logic tổ hợp giảm 43%. Cây clock tăng nhẹ (thêm 7 buffer `clkbuf_4` ở lá).
- Gần 95% công suất nằm ở flip-flop và cây clock. Giảm cây clock (cấu hình CTS) và clock gating là hai cách giảm công suất hiệu quả nhất.
- Leakage chỉ đáng kể ở 100 °C (7.1 µW, khoảng 2%).
- IR drop: trung bình 9.5 µV, xấu nhất 41 µV, không đáng kể so với 1.8 V.

## Performance

### Slack theo corner (clock 40 ns)

| Corner | Setup WNS | Setup slack reg→reg | Hold slack | Skew (setup) |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | +22.81 ns | +30.98 ns | +0.84 ns | 0.32 ns |
| tt, 25 °C, 1.80 V | +23.24 ns | +35.64 ns | +0.31 ns | 0.29 ns |
| ff, −40 °C, 1.95 V | +23.41 ns | +37.21 ns | +0.106 ns | 0.28 ns |

Bảng trên lấy corner `max_*` cho setup và `min_*` cho hold. Bảng đủ 9 corner ở [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt).

- **Đường setup xấu nhất** vẫn là đường tổ hợp từ chân vào sang chân ra, `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Slack thấp hơn các đường khác vì SDC trừ đi 8 ns delay ngoài ở đầu vào và 8 ns ở đầu ra.
- **Đường reg→reg xấu nhất** ở corner ss tốt hơn 2.4 ns so với trước (+30.98 so với +28.58 ns). Ở `main` một đường reg→reg đứng thứ 3 trong các đường xấu nhất của corner ss; ở bản mới các đường đứng đầu đều là đường ra chân `uo_out`.
- **Hold** sát nhất ở corner ff (+0.106 ns). Resizer chèn 132 buffer để sửa hold (trước là 153); trước layout có 6 vi phạm hold, xấu nhất −0.021 ns.
- Không có vi phạm max slew và max cap. Còn 1 vi phạm max fanout ở gốc cây clock `clkbuf_0_clk`, như trước. Đây không phải tiêu chí loại của Tiny Tapeout.

### Tần số tối đa ước lượng

Tính từ setup slack của đường reg→reg: chu kỳ tối thiểu ≈ 40 ns − slack. Đây là ước lượng; chưa chạy lại flow ở tần số cao hơn, mà khi chạy lại thì cây clock và buffer sẽ khác.

| Corner | Chu kỳ tối thiểu | Fmax ước lượng | Trước |
|---|---|---|---|
| ss, 100 °C, 1.60 V | ~9.0 ns | **~111 MHz** | ~88 MHz |
| tt, 25 °C, 1.80 V | ~4.4 ns | ~229 MHz | ~181 MHz |
| ff, −40 °C, 1.95 V | ~2.8 ns | ~358 MHz | ~304 MHz |

Ở 25 MHz thiết kế còn dư khoảng 4.4 lần so với corner xấu nhất. Tốc độ baud tối đa là f<sub>clk</sub>/16 (16 mẫu mỗi bit), tức 1.5625 Mbaud ở 25 MHz.

## Area

### Kích thước

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² (1 ô Tiny Tapeout) |
| Core | 16 493 µm² |
| Diện tích cell (không tính filler) | 10 729 µm² |
| Mật độ (utilization) | 65.1% |
| Chiều dài dây sau route | 22 854 µm |

### Sau tổng hợp và sau P&R

| | Sau tổng hợp (Yosys) | Sau P&R |
|---|---|---|
| Số cell | 671 | 1 152 (thêm 225 tap, 1 749 filler) |
| Diện tích cell | 8 265 µm² | 10 729 µm² (+30%) |
| Gate equivalent (NAND2_1 = 3.7536 µm²) | ~2 202 GE | ~2 783 GE (không tính tap) |
| Flip-flop | 146 (94 `dfrtp_2`, 13 `dfstp_2`, 39 `dfxtp_2`) | 146 |

Diện tích tăng 30% sau P&R vì thêm buffer sửa timing/hold, cây clock và tap cell.

### Phân bổ diện tích sau P&R

| Loại cell | Số lượng | Diện tích (µm²) | Tỉ lệ | Trước (µm²) |
|---|---|---|---|---|
| Flip-flop | 146 | 3 641.0 | 33.9% | 4 070.2 |
| Logic tổ hợp | 493 | 4 535.6 | 42.3% | 5 043.6 |
| Buffer sửa timing (gồm 132 buffer hold) | 189 | 970.9 | 9.0% | 1 068.5 |
| Buffer cây clock | 65 | 1 166.1 | 10.9% | 1 113.6 |
| Tap cell | 225 | 281.5 | 2.6% | 281.5 |
| Buffer, inverter và diode antenna khác | 34 | 133.9 | 1.2% | 98.8 |
| **Tổng** | **1 152** | **10 729.0** | **100%** | **11 676.2** |

Số trong [../syn/out/stat.txt](../syn/out/stat.txt) (6 297 µm², chỉ `apb_uart`) là của RTL trước khi tối ưu; thư mục `syn/` chưa được chạy lại.

## Kiểm chứng sau layout

| Mục | Kết quả |
|---|---|
| Test cocotb của TT (4 test), RTL và netlist sau P&R (`pnl`, Icarus) | 4/4 PASS và 4/4 PASS |
| Suite `spi` của đội (25 test × seed 1, 7, 2026) trên netlist sau P&R (`nl`, Questa 10.7c, cell model `FUNCTIONAL`, `UNIT_DELAY=#1`) | 75/75 PASS |
| Lockstep netlist sau P&R so với RTL `main` (`dv/lockstep/tb_ls_tt.sv`, seed 1, 2, 3 × 1 triệu chu kỳ) | 0 sai khác, 0 chu kỳ có X ở chân ra (các thanh ghi không reset không gây X ở mức cổng) |

## Hướng tối ưu tiếp

- **Cây clock** (59% công suất, 1 166 µm²): CTS dùng 33 `clkbuf_16` cho 146 flip-flop. Giới hạn `CTS_CLK_BUFFERS` ở `clkbuf_4`/`clkbuf_8` và `CTS_ROOT_BUFFER` ở `clkbuf_8` có thể giảm đáng kể công suất và diện tích; cần chạy lại flow để xác nhận.
- **Buffer hold** (132 `clkbuf_2`): `EXTRA_EXCLUDED_CELLS` đang loại cả `dlygate4sd*`; thử chỉ loại `clkdlybuf4s*` để resizer dùng ô delay thay cho chuỗi 2–3 buffer.
- **Clock gating** cho các thanh ghi cấu hình (TXDATA, CFG, BAUD, IER), thanh ghi dịch SPI và RXDATA.

## Nguồn số liệu

| Số liệu | File |
|---|---|
| Mọi chỉ số | [reports/metrics.csv](reports/metrics.csv) |
| Công suất | [reports/power_nom_tt.rpt](reports/power_nom_tt.rpt); ss và ff nằm trong `runs/wokwi/56-openroad-stapostpnr/<corner>/power.rpt` của lần chạy |
| Timing | [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt), [reports/setup_max_ss.rpt](reports/setup_max_ss.rpt), [reports/hold_min_ff.rpt](reports/hold_min_ff.rpt) |
| Diện tích sau tổng hợp | [reports/yosys_stat.rpt](reports/yosys_stat.rpt) |
| Phân bổ diện tích sau P&R | `design__instance__area__class:*` trong [reports/metrics.csv](reports/metrics.csv) |
