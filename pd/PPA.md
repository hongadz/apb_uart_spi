# Kết quả PPA — `tt_um_hust_apb_uart`

PPA (Power, Performance, Area) của wrapper Tiny Tapeout sau khi harden bằng LibreLane 3.0.17.
Công nghệ sky130, thư viện `sky130_fd_sc_hd`, ô 1×1, clock mục tiêu 25 MHz (40 ns).
Mọi số liệu lấy từ lần chạy ngày 14/12/2026 trên nhánh `opt/rtl-area-v2`: RTL tối ưu lần 2 và `config/config.json` đã tối ưu (cây clock, hold margin, mật độ, synth), sau P&R và trích ký sinh (SPEF), trừ khi ghi khác.
Cột "`main`" là RTL và config của `main` (commit `8ac26b7`); cột "RTL mới" là RTL của nhánh với config cũ. Cả ba chạy bằng cùng flow và PDK (xem [local/README.md](local/README.md)); chạy lại `main` cho report trùng từng byte với bản đã lưu ở `main`.

## Tóm tắt

| | Giá trị | `main` |
|---|---|---|
| **Power** | 0.30 mW (tt, 25 °C, 1.80 V, ở 25 MHz) | 0.50 mW |
| **Performance** | Đạt 25 MHz ở cả 9 corner. Setup slack nhỏ nhất +22.68 ns, hold slack nhỏ nhất +0.058 ns | +22.62 ns / +0.107 ns |
| **Area** | Die 17 955 µm² (161.00 × 111.52 µm). Cell **9 373 µm²**, mật độ **56.8%** | 11 676 µm², 70.8% |

## So sánh

| | `main` | RTL mới | **RTL mới + config mới** | So với `main` |
|---|---|---|---|---|
| Diện tích sau tổng hợp | 9 194 µm² | 8 265 µm² | 8 155 µm² | −11.3% |
| Flip-flop | 161 | 146 | 146 | −15 |
| Diện tích cell sau P&R | 11 676 µm² | 10 729 µm² | **9 373 µm²** | **−19.7%** |
| Mật độ | 70.8% | 65.1% | 56.8% | |
| Cây clock | 58 buffer, 1 114 µm² | 65 buffer, 1 166 µm² | 65 buffer, 405 µm² | −64% |
| Buffer sửa hold | 153 | 132 | 35 | −118 |
| Chiều dài dây | 23 147 µm | 22 854 µm | 19 808 µm | −14.4% |
| **Công suất (tt)** | 495.9 µW | 462.7 µW | **299.1 µW** | **−39.7%** |
| Setup WNS / reg→reg (ss) | +22.62 / +28.58 ns | +22.81 / +30.98 ns | +22.68 / +31.21 ns | |
| Hold WNS (ff) | +0.107 ns | +0.106 ns | +0.058 ns | |

### Thay đổi RTL

Chức năng ở mọi chân giữ nguyên từng chu kỳ, kiểm bằng `dv/lockstep/`:

- `spi2apb`: tham số `DATA_W`; wrapper TT dùng thanh ghi dịch 16 bit thay vì 32 bit, vì `uart_regs` chỉ dùng `pwdata[15:0]` và luôn trả `prdata[31:16] = 0`.
- `uart_baud_gen`: đếm lùi, chỉ dò 0 trên 11 bit; bỏ bộ cộng `div_int + carry − 1` và bộ so sánh `>=` 13 bit. Bộ đếm `rem` không reset.
- `uart_rx_dp`: `data`, `perr`, `ferr`, `par_acc` không reset và không xoá khi soft reset (luôn được xoá ở start hợp lệ trước khi dùng).

Trong 146 flip-flop có 39 flip-flop không reset (`dfxtp`): 16 của thanh ghi dịch SPI, 12 của `rem`, 11 của bộ thu.

### Thay đổi cấu hình flow (`config/config.json`)

| Biến | Cũ | Mới | Tác dụng |
|---|---|---|---|
| `CTS_ROOT_BUFFER` | `clkbuf_16` (mặc định) | `clkbuf_2` | Với mặc định, CTS dựng 33 `clkbuf_16` cho 146 flip-flop: cây clock chiếm 59% công suất |
| `CTS_CLK_BUFFERS` | `clkbuf_8`, `clkbuf_4`, `clkbuf_2` (mặc định) | `clkbuf_4`, `clkbuf_2` | Cây clock 1 166 → 405 µm², công suất cây clock 273 → 116 µW |
| `PL_RESIZER_HOLD_SLACK_MARGIN` / `GRT_RESIZER_HOLD_SLACK_MARGIN` | 0.1 / 0.05 | 0.05 / 0.02 | Buffer hold 132 → 35; hold slack cuối vẫn ≥ +0.058 ns ở cả 9 corner |
| `PL_TARGET_DENSITY_PCT` | 60 | 75 | Dây ngắn hơn |
| `SYNTH_STRATEGY` | `AREA 0` (mặc định) | `AREA 2` | Logic tổ hợp nhỏ hơn một chút |

Các biến này được chọn từ 22 lần chạy thử (mỗi lần đổi một nhóm biến rồi tổ hợp), cùng RTL, cùng PDK:

| Lần chạy | Diện tích cell | Công suất tt | Hold WNS | Ghi chú |
|---|---|---|---|---|
| Config cũ | 10 729 | 462.7 | 0.106 | mốc |
| Gốc `clkbuf_8` | 10 340 | 376.4 | 0.105 | |
| Hold margin 0.05 / 0.02 | 10 260 | 459.4 | 0.059 | |
| `SYNTH_STRATEGY AREA 2` | 10 620 | 456.5 | 0.109 | |
| Mật độ 75% | 10 710 | 455.9 | 0.105 | |
| `AREA 3`; cho phép `dlygate4sd*` làm buffer hold; `SYNTH_ABC_AREA_USE_NF` | lớn hơn | ≈ | | bỏ |
| `CTS_SINK_CLUSTERING_*`, `CTS_DISABLE_POST_PROCESSING` | không đổi | không đổi | | bỏ |
| Gộp, gốc `clkbuf_8` | 9 807 | 371.0 | 0.058 | |
| Gộp, gốc `clkbuf_4` | 9 580 | 333.6 | 0.059 | |
| Gộp, gốc `clkbuf_4`, buffer `clkbuf_4/2` | 9 485 | 315.9 | 0.058 | phương án dự phòng (xem dưới) |
| **Gộp, gốc `clkbuf_2`, buffer `clkbuf_4/2`** | **9 373** | **299.1** | **0.058** | **chọn** |
| Gộp, gốc `clkbuf_4`, hold margin 0.08 / 0.05 | 9 836 | 337.7 | 0.088 | nếu muốn biên hold lớn hơn |

Mọi lần chạy trong bảng đều đạt signoff: 0 vi phạm setup, hold, max slew, max cap; DRC, LVS, antenna đạt.

**Lưu ý về gốc cây clock:** `clkbuf_0_clk` (giờ là `clkbuf_2`) kéo 16 buffer, slew trên net gốc ở corner ss là 0.67 ns, dưới giới hạn 0.75 ns nhưng biên mỏng; skew setup ở ss tăng từ 0.32 lên 0.38 ns. Nếu muốn biên lớn hơn, đổi `CTS_ROOT_BUFFER` sang `clkbuf_4` (đổi lại +112 µm², +17 µW).

Bảng PDK `no_synth.cells` loại 141 cell `_1` khỏi tổng hợp, nên mọi cell logic đều là `_2`. Không đổi file này: đó là mặc định của PDK cho Tiny Tapeout.

## Power

Báo cáo `report_power` của OpenSTA ở corner `nom`. Hệ số chuyển mạch (switching activity) là giá trị mặc định của công cụ, không lấy từ mô phỏng, nên đây là số ước lượng.

| Corner | Internal | Switching | Leakage | **Tổng** | `main` |
|---|---|---|---|---|---|
| ss, 100 °C, 1.60 V | 174.6 µW | 59.0 µW | 5.94 µW | **239.6 µW** | 400.9 µW |
| tt, 25 °C, 1.80 V | 222.8 µW | 76.3 µW | 0.010 µW | **299.1 µW** | 495.9 µW |
| ff, −40 °C, 1.95 V | 257.2 µW | 91.1 µW | 0.016 µW | **348.3 µW** | 574.9 µW |

Phân bổ ở corner tt:

| Nhóm | Công suất | Tỉ lệ | `main` |
|---|---|---|---|
| Flip-flop (sequential) | 162.4 µW | 54.3% | 185.0 µW |
| Cây clock | 115.5 µW | 38.6% | 263.4 µW |
| Logic tổ hợp | 21.2 µW | 7.1% | 47.5 µW |

- Cây clock giảm 56% so với `main`: từ 53% xuống 39% tổng công suất. Flip-flop giờ là phần lớn nhất; giảm tiếp cần clock gating cho các thanh ghi ít đổi (TXDATA, CFG, BAUD, IER, thanh ghi dịch SPI, RXDATA).
- Leakage chỉ đáng kể ở 100 °C (5.9 µW, khoảng 2.5%).
- IR drop: trung bình 6.2 µV, xấu nhất 26 µV, không đáng kể so với 1.8 V.

## Performance

### Slack theo corner (clock 40 ns)

| Corner | Setup WNS | Setup slack reg→reg | Hold slack | Skew (setup) |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | +22.68 ns | +31.21 ns | +0.69 ns | 0.38 ns |
| tt, 25 °C, 1.80 V | +23.19 ns | +35.84 ns | +0.24 ns | 0.33 ns |
| ff, −40 °C, 1.95 V | +23.38 ns | +37.37 ns | +0.058 ns | 0.30 ns |

Bảng trên lấy corner `max_*` cho setup và `min_*` cho hold. Bảng đủ 9 corner ở [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt).

- **Đường setup xấu nhất** vẫn là đường tổ hợp từ chân vào sang chân ra, `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Slack thấp hơn các đường khác vì SDC trừ đi 8 ns delay ngoài ở đầu vào và 8 ns ở đầu ra.
- **Hold** sát nhất ở corner ff (+0.058 ns), nhỏ hơn trước vì đã giảm hold margin của resizer; trước layout có 5 vi phạm hold (xấu nhất −0.021 ns), resizer chèn 35 buffer để sửa.
- Không có vi phạm max slew và max cap. Còn 1 vi phạm max fanout ở gốc cây clock `clkbuf_0_clk` (fanout 16, giới hạn 10), như ở `main`. Đây không phải tiêu chí loại của Tiny Tapeout.

### Tần số tối đa ước lượng

Tính từ setup slack của đường reg→reg: chu kỳ tối thiểu ≈ 40 ns − slack. Đây là ước lượng; chưa chạy lại flow ở tần số cao hơn, mà khi chạy lại thì cây clock và buffer sẽ khác.

| Corner | Chu kỳ tối thiểu | Fmax ước lượng | `main` |
|---|---|---|---|
| ss, 100 °C, 1.60 V | ~8.8 ns | **~114 MHz** | ~88 MHz |
| tt, 25 °C, 1.80 V | ~4.2 ns | ~240 MHz | ~181 MHz |
| ff, −40 °C, 1.95 V | ~2.6 ns | ~380 MHz | ~304 MHz |

Ở 25 MHz thiết kế còn dư khoảng 4.5 lần so với corner xấu nhất. Tốc độ baud tối đa là f<sub>clk</sub>/16 (16 mẫu mỗi bit), tức 1.5625 Mbaud ở 25 MHz.

## Area

### Kích thước

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² (1 ô Tiny Tapeout) |
| Core | 16 493 µm² |
| Diện tích cell (không tính filler) | 9 373 µm² |
| Mật độ (utilization) | 56.8% |
| Chiều dài dây sau route | 19 808 µm |

### Sau tổng hợp và sau P&R

| | Sau tổng hợp (Yosys) | Sau P&R |
|---|---|---|
| Số cell | 653 | 1 033 (thêm 225 tap, 2 108 filler) |
| Diện tích cell | 8 155 µm² | 9 373 µm² (+15%) |
| Gate equivalent (NAND2_1 = 3.7536 µm²) | ~2 173 GE | ~2 422 GE (không tính tap) |
| Flip-flop | 146 (94 `dfrtp_2`, 13 `dfstp_2`, 39 `dfxtp_2`) | 146 |

Diện tích chỉ tăng 15% sau P&R (`main`: +27%) vì cây clock và buffer hold nhỏ đi nhiều.

### Phân bổ diện tích sau P&R

| Loại cell | Số lượng | Diện tích (µm²) | Tỉ lệ | `main` (µm²) |
|---|---|---|---|---|
| Flip-flop | 146 | 3 641.0 | 38.8% | 4 070.2 |
| Logic tổ hợp | 484 | 4 475.5 | 47.8% | 5 043.6 |
| Buffer sửa timing (gồm 35 buffer hold) | 89 | 471.7 | 5.0% | 1 068.5 |
| Buffer cây clock | 65 | 405.4 | 4.3% | 1 113.6 |
| Tap cell | 225 | 281.5 | 3.0% | 281.5 |
| Buffer, inverter và diode antenna khác | 24 | 97.6 | 1.0% | 98.8 |
| **Tổng** | **1 033** | **9 372.7** | **100%** | **11 676.2** |

Số trong [../syn/out/stat.txt](../syn/out/stat.txt) (6 297 µm², chỉ `apb_uart`) là của RTL trước khi tối ưu; thư mục `syn/` chưa được chạy lại.

## Kiểm chứng sau layout

| Mục | Kết quả |
|---|---|
| Test cocotb của TT (4 test), RTL và netlist sau P&R (`pnl`, Icarus) | 4/4 PASS và 4/4 PASS |
| Suite `spi` của đội (25 test × seed 1, 7, 2026) trên netlist sau P&R (`nl`, Questa 10.7c, cell model `FUNCTIONAL`, `UNIT_DELAY=#1`) | 75/75 PASS |
| Lockstep netlist sau P&R so với RTL `main` (`dv/lockstep/tb_ls_tt.sv`, seed 1, 2, 3 × 1 triệu chu kỳ) | 0 sai khác, 0 chu kỳ có X ở chân ra |
| GLS có timing (SDF, `pd/local/gl_sdf.sh`) ở corner ss / tt / ff: suite `spi` (25 test) | Không có lỗi chức năng. tt, ff: 24 PASS; ss: 0 PASS. Các test còn lại chỉ báo hai assertion `ap_miso_idle*` của `tt_checker`: hai assertion này giả định đường tổ hợp `cs_n → miso` không có delay, trong khi delay thật là 0.5–1.3 ns (xem dưới) |
| GLS có timing: lockstep netlist + SDF so với RTL `main`, 3 corner × seed 1, 2 × 1 triệu chu kỳ | 0 sai khác, 0 chu kỳ có X, 0 vi phạm setup/hold/recovery/removal (trừ tầng đầu `sync2`, nơi vi phạm là đúng bản chất vì nhận chân vào bất đồng bộ) |

Về hai assertion `ap_miso_idle` và `ap_miso_idle_at_cs_rise`: MISO = `miso_q & ~spi_cs_n` là cổng tổ hợp ra chân. Ví dụ ở SPI-14, corner tt: `cs_n` lên ở 256 619.6 ns, sườn clock ở 256 620.0 ns, MISO về 0 ở khoảng 256 620.5 ns (0.8 ns sau `cs_n`). `ap_miso_idle` lấy mẫu ở sườn clock nên thấy MISO = 1; `ap_miso_idle_at_cs_rise` chỉ cho 1 ns, không đủ ở corner ss (khoảng 1.3 ns). Đây là giới hạn của assertion viết cho mô phỏng không delay, không phải lỗi mạch.

## Hướng tối ưu tiếp

- **Clock gating** cho các thanh ghi ít đổi (TXDATA, CFG, BAUD, IER, thanh ghi dịch SPI, RXDATA): flip-flop giờ chiếm 54% công suất, phần lớn là công suất clock ở chân flip-flop.
- **Công suất theo hoạt động thực:** lấy VCD/SAIF từ mô phỏng thay cho hệ số chuyển mạch mặc định.

## Nguồn số liệu

| Số liệu | File |
|---|---|
| Mọi chỉ số | [reports/metrics.csv](reports/metrics.csv) |
| Công suất | [reports/power_nom_tt.rpt](reports/power_nom_tt.rpt); ss và ff nằm trong `runs/wokwi/56-openroad-stapostpnr/<corner>/power.rpt` của lần chạy |
| Timing | [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt), [reports/setup_max_ss.rpt](reports/setup_max_ss.rpt), [reports/hold_min_ff.rpt](reports/hold_min_ff.rpt) |
| Diện tích sau tổng hợp | [reports/yosys_stat.rpt](reports/yosys_stat.rpt) |
| Phân bổ diện tích sau P&R | `design__instance__area__class:*` trong [reports/metrics.csv](reports/metrics.csv) |
| Các lần chạy thử cấu hình | chạy bằng `pd/local/run_pd.sh` sau khi đổi `config/config.json` |
