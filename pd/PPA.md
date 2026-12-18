# Kết quả PPA — `tt_um_hust_apb_uart`

PPA (Power, Performance, Area) của wrapper Tiny Tapeout sau khi harden bằng LibreLane 3.0.17.
Công nghệ sky130, thư viện `sky130_fd_sc_hd`, ô 1×1, clock mục tiêu 25 MHz (40 ns).
Mọi số liệu lấy từ lần chạy ngày 18/12/2026 với RTL của `main` (RTL tối ưu lần 2 từ nhánh `opt/rtl-area-v2`, đã gộp vào `main`; mọi flip-flop reset theo `presetn`) và `config/config.json` tối ưu lần 3 (cây clock, hold margin, mật độ, cho phép cell cỡ _1 khi tổng hợp, giới hạn fanout/slew), sau P&R và trích ký sinh (SPEF), trừ khi ghi khác.
Cột "Trước" là bản ngày 15/12/2026 (commit `a84ceee`, chỉ dùng cell cỡ _2). Cột "`main`" là RTL và config của `main` trước khi gộp nhánh đó (commit `8ac26b7`), không phải `main` hiện tại. Mọi lần chạy dùng cùng flow và PDK (xem [local/README.md](local/README.md)); chạy lại cho netlist trùng từng byte.

## Bảng PPA

| Max baudrate | Max frequency | Power (PVT: SS, TT, FF) | Area |
|---|---|---|---|
| **1 562 500 baud** ở 25 MHz (D = 1, f<sub>clk</sub>/16). Đo trên netlist sau P&R + SDF ở ss/tt/ff: bit trên chân `tx` dài 640.01–640.09 ns (1 562 282–1 562 474 baud), RX nhận đúng ở lệch ±2 % | **140.1 MHz** (STA, corner xấu nhất ss, 100 °C, 1.60 V; mọi đường flip-flop → flip-flop). tt: 274.0 MHz, ff: 414.9 MHz. Mô phỏng netlist + SDF ở ss chạy đúng ở 142.9 MHz | Ở 25 MHz, hoạt động lấy từ mô phỏng (VCD): **SS 211.8 µW**, **TT 266.3 µW**, **FF 311.2 µW** | **8 224 µm²** ☑ chỉ standard cell (không tính filler; có 225 tap cell). Die 17 955 µm², core 16 493 µm² |

- **Max baudrate:** bộ chia phân số có D = div_int + div_frac/16 ≥ 1 (div_int = 0 bị E5 chặn), mỗi bit 16·D chu kỳ, nên baud tối đa là f<sub>clk</sub>/16. Đo bằng test `MEAS-BAUD` ([../dv/tb/spi/t_meas.sv](../dv/tb/spi/t_meas.sv)) trên netlist sau P&R có SDF ở ss, tt, ff ([local/meas.sh](local/meas.sh), [reports/meas.rpt](reports/meas.rpt)): BAUD = 0x0001, khung 8N1 và 8E2; TX 64 ký tự, độ rộng bit đo trên chân `tx` 640.01–640.09 ns (danh định 640 ns); RX 96 ký tự từ UART ngoài ở 1 562 500 baud lệch −2 %, 0, +2 %, đọc lại qua SPI. 0 lỗi, 0 vi phạm timing ở cả 3 corner. Trên RTL, `TX-06` (D = 1 và 2) và `RX-20` (100 khung liền nhau ở 115 200 … 921 600 baud, lệch ±2 %) cũng PASS.
- **Max frequency:** STA trên layout này ([reports/fmax.rpt](reports/fmax.rpt), script [local/fmax.sh](local/fmax.sh)), kiểm lại bằng mô phỏng lockstep netlist + SDF so với RTL ([../dv/lockstep/tb_ls_fmax.sv](../dv/lockstep/tb_ls_fmax.sv)): ở corner ss chạy đúng, 0 vi phạm timing ở 138.9 và 142.9 MHz. Xem [Tần số tối đa](#tần-số-tối-đa).
- **Power:** OpenSTA `report_power` ở corner `nom`, hoạt động (switching activity) của mọi pin (3 053/3 053) lấy từ VCD của mô phỏng netlist + SDF ở chính corner đó, với tải `MEAS-PWR`: RP2040 điều khiển qua SPI, UART phát và nhận liên tục ở 115 200 baud, cửa sổ 1 ms ([reports/power_vcd_nom_tt_025C_1v80.rpt](reports/power_vcd_nom_tt_025C_1v80.rpt) và hai corner kia). Xem [Power](#power).
- **Area:** chỉ tính standard cell, gồm tap cell, không tính filler/decap. Sau tổng hợp (trước P&R): 7 052 µm².

## Tóm tắt

| | Giá trị | Trước | `main` |
|---|---|---|---|
| **Power** | 0.27 mW (tt, 25 °C, 1.80 V, ở 25 MHz, hoạt động từ mô phỏng; 0.26 mW với hệ số chuyển mạch mặc định) | 0.27 mW (hệ số mặc định) | 0.50 mW |
| **Performance** | Đạt 25 MHz ở cả 9 corner. Setup slack nhỏ nhất +22.88 ns, hold slack nhỏ nhất +0.059 ns. Fmax đo được 140.1 MHz (ss) | +22.65 / +0.056 ns, 127.1 MHz | +22.62 / +0.107 ns |
| **Area** | Die 17 955 µm² (161.00 × 111.52 µm). Cell **8 224 µm²**, mật độ **49.9%** | 9 373 µm², 56.8% | 11 676 µm², 70.8% |

## So sánh

| | `main` | Trước | **Bản này** | So với trước |
|---|---|---|---|---|
| Diện tích sau tổng hợp | 9 194 µm² | 8 264 µm² | **7 052 µm²** | −14.7% |
| Flip-flop | 161 | 146 (đều có reset) | 146 (đều có reset) | |
| Diện tích cell sau P&R | 11 676 µm² | 9 373 µm² | **8 224 µm²** | **−12.3%** |
| Mật độ | 70.8% | 56.8% | 49.9% | |
| Cây clock | 58 buffer, 1 114 µm² | 63 buffer, 390 µm² | 32 cell, 325 µm² | −17% |
| Buffer sửa hold | 153 | 26 | 24 | |
| Chiều dài dây | 23 147 µm | 19 136 µm | 17 799 µm | −7.0% |
| **Công suất (tt)** | 495.9 µW | 273.8 µW | **262.7 µW** | −4.1% |
| Setup WNS / reg→reg (ss) | +22.62 / +28.58 ns | +22.65 / +32.14 ns | +22.88 / +32.87 ns | |
| Hold WNS (ff) | +0.107 ns | +0.056 ns | +0.059 ns | |
| Fmax đường reg→reg (ss) | ~88 MHz (ước lượng) | 127.1 MHz | **140.1 MHz** | +10% |

Phần giảm so với `main` đến từ ba lần tối ưu: RTL (11 676 → 10 729 µm² sau P&R khi giữ config cũ), config lần 2 (10 729 → 9 373 µm²: cây clock, hold margin, mật độ) và config lần 3 (9 373 → 8 224 µm²: cell cỡ _1, fanout, slew).

### Thay đổi RTL

Chức năng ở mọi chân giữ nguyên từng chu kỳ, kiểm bằng `dv/lockstep/`:

- `spi2apb`: tham số `DATA_W`; wrapper TT dùng thanh ghi dịch 16 bit thay vì 32 bit, vì `uart_regs` chỉ dùng `pwdata[15:0]` và luôn trả `prdata[31:16] = 0`.
- `uart_baud_gen`: đếm lùi, chỉ dò 0 trên 11 bit; bỏ bộ cộng `div_int + carry − 1` và bộ so sánh `>=` 13 bit.
- **Mọi flip-flop reset theo `presetn`** (đặc tả mục 1: `presetn` tác động không đồng bộ). Một bản trung gian bỏ reset ở 39 flip-flop dữ liệu (thanh ghi dịch SPI, `rem`, 4 thanh ghi của bộ thu); thêm lại reset tốn +109 µm² sau tổng hợp nhưng sau P&R diện tích không đổi (9 373 µm²) và công suất không tăng (299.1 → 273.8 µW, trong sai số của ước lượng), nên giữ reset đầy đủ. Bộ thu cũng xoá lại các thanh ghi này khi soft reset, như `main`.

### Thay đổi cấu hình flow, lần 3: cell cỡ _1 (18/12/2026)

File `no_synth.cells` mặc định của PDK (`SYNTH_EXCLUDED_CELL_FILE`) loại mọi cell cỡ _1 khỏi tổng hợp, nên ở bản trước mọi cell logic và flip-flop đều là _2. Bản này dùng [config/no_synth_area.cells](config/no_synth_area.cells): danh sách đó bỏ đi các cổng logic và flip-flop cỡ _1 (cùng `mux2i_1`, `maj3_1`); cell clock, delay, latch, scan và tristate vẫn bị loại. RTL không đổi; netlist mới được chứng minh tương đương hình thức với RTL.

| Biến | Trước | Mới | Tác dụng |
|---|---|---|---|
| `SYNTH_EXCLUDED_CELL_FILE` | `no_synth.cells` của PDK | `dir::no_synth_area.cells` | Tổng hợp được dùng cell _1: diện tích sau tổng hợp 8 264 → 7 052 µm² |
| `SYNTH_STRATEGY` | `AREA 2` | `AREA 0` | Với cell _1, `AREA 0` nhỏ hơn `AREA 2` một chút và không để lại vi phạm slew |
| `MAX_FANOUT_CONSTRAINT` | 10 (mặc định) | 16 | Ít buffer fanout hơn, cây clock nhỏ hơn (390 → 325 µm²). Tiny Tapeout không kiểm fanout |
| `DESIGN_REPAIR_MAX_SLEW_PCT` / `GRT_DESIGN_REPAIR_MAX_SLEW_PCT` | 40 / 30 | 30 / 20 | Ít buffer sửa slew hơn; vẫn 0 vi phạm max slew ở cả 9 corner |

Chọn từ 11 lần chạy (chạy song song, cùng RTL và PDK). Diện tích cell sau P&R (µm²):

| Lần chạy | Diện tích cell | Vi phạm slew | Hold WNS | Ghi chú |
|---|---|---|---|---|
| Config trước (cell _2) | 9 373 | 0 | 0.056 | mốc, trùng bản trước |
| Cell _1, `AREA 2` | 8 494 | 4 | 0.059 | bỏ |
| Cell _1, `AREA 0` | 8 469 | 0 | 0.061 | |
| Cell _1, `AREA 3` | 9 161 | 0 | 0.049 | lớn hơn |
| Cell _1, `AREA 0`, fanout 16 | 8 494 | 0 | 0.059 | |
| Cell _1, `AREA 0`, slew 20 / 10 | 8 310 | 11 | 0.059 | bỏ |
| Cell _1, `AREA 0`, fanout 16, slew 20 / 10 | 8 157 | 6 | 0.061 | bỏ |
| Thêm `mux2i_1`, `maj3_1` | 8 456 | 0 | 0.057 | |
| Thêm `mux2i_1`, `maj3_1`, fanout 16 | 8 553 | 0 | 0.059 | |
| Thêm `mux2i_1`, `maj3_1`, slew 30 / 20 | 8 329 | 5 | 0.055 | bỏ |
| **Thêm `mux2i_1`, `maj3_1`, fanout 16, slew 30 / 20** | **8 224** | **0** | **0.059** | **chọn** |

Mọi lần chạy trong bảng đều đạt setup/hold ở 9 corner, DRC, LVS, antenna; các lần có vi phạm max slew bị loại.

### Thay đổi cấu hình flow, lần 2 (15/12/2026)

| Biến | Cũ | Mới | Tác dụng |
|---|---|---|---|
| `CTS_ROOT_BUFFER` | `clkbuf_16` (mặc định) | `clkbuf_2` | Với mặc định, CTS dựng 33 `clkbuf_16` cho 146 flip-flop: cây clock chiếm 59% công suất |
| `CTS_CLK_BUFFERS` | `clkbuf_8`, `clkbuf_4`, `clkbuf_2` (mặc định) | `clkbuf_4`, `clkbuf_2` | Cây clock 1 166 → 405 µm², công suất cây clock 273 → 116 µW (lần chạy thử) |
| `PL_RESIZER_HOLD_SLACK_MARGIN` / `GRT_RESIZER_HOLD_SLACK_MARGIN` | 0.1 / 0.05 | 0.05 / 0.02 | Buffer hold 132 → 35 (lần chạy thử), 26 ở bản 15/12, 24 ở bản này |
| `PL_TARGET_DENSITY_PCT` | 60 | 75 | Dây ngắn hơn |
| `SYNTH_STRATEGY` | `AREA 0` (mặc định) | `AREA 2` | Logic tổ hợp nhỏ hơn một chút (lần 3 trả về `AREA 0`, xem trên) |

Các biến này được chọn từ 22 lần chạy thử (mỗi lần đổi một nhóm biến rồi tổ hợp), cùng PDK, trên bản RTL trung gian (39 flip-flop không reset):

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
| Bản 15/12: cấu hình đã chọn, mọi flip-flop có reset | 9 373 | 273.8 | 0.056 | |

**Lưu ý về gốc cây clock:** `clkbuf_0_clk` (`clkbuf_2`) kéo 16 `clkbuf_4`, slew trên net gốc ở corner ss là 0.69 ns, dưới giới hạn 0.75 ns nhưng biên mỏng. Nếu muốn biên lớn hơn, đổi `CTS_ROOT_BUFFER` sang `clkbuf_4` (ở bản 15/12: +112 µm², +17 µW).

## Power

### Theo hoạt động từ mô phỏng (VCD)

[local/meas.sh](local/meas.sh) mô phỏng netlist sau P&R có SDF ở từng corner (Questa 10.7c), ghi VCD của mọi net và chân cell của DUT, rồi OpenSTA (`read_vcd`, [local/power_vcd.tcl](local/power_vcd.tcl)) gán hoạt động cho 3 053/3 053 pin và chạy `report_power` ở corner `nom` tương ứng, 25 MHz.

| Corner | Tải liên tục (`MEAS-PWR`) | Rảnh (`MEAS-IDLE`) |
|---|---|---|
| ss, 100 °C, 1.60 V | **211.8 µW** | 208.9 µW |
| tt, 25 °C, 1.80 V | **266.3 µW** | 262.6 µW |
| ff, −40 °C, 1.95 V | **311.2 µW** | 306.6 µW |

- **Tải liên tục:** CPU (SPI) ghi TXDATA + start_tx, chờ chân `tx_done` rồi phát tiếp; UART ngoài phát liên tục vào `rx` (tuân `rts_n`); CPU đọc STAT rồi RXDATA mỗi khi `irq` lên. 115 200 baud 8N1, cửa sổ 1 ms (7 ký tự phát, 8 ký tự đọc; SPI gần như luôn bận). VCD lấy từ mô phỏng có SDF của chính corner đó.
- **Rảnh:** đã cấu hình, chỉ clock chạy; VCD của mô phỏng tt dùng cho cả 3 corner.
- Tải và rảnh chỉ chênh khoảng 1.5 %: cây clock (82 / 103 / 121 µW ở ss / tt / ff) và chân clock của 146 flip-flop tiêu thụ như nhau bất kể dữ liệu, vì thiết kế không có clock gating; bộ sinh baud cũng đếm mỗi chu kỳ.
- Báo cáo: [reports/power_vcd_nom_ss_100C_1v60.rpt](reports/power_vcd_nom_ss_100C_1v60.rpt), [power_vcd_nom_tt_025C_1v80.rpt](reports/power_vcd_nom_tt_025C_1v80.rpt), [power_vcd_nom_ff_n40C_1v95.rpt](reports/power_vcd_nom_ff_n40C_1v95.rpt), [power_idle_nom_tt_025C_1v80.rpt](reports/power_idle_nom_tt_025C_1v80.rpt), tóm tắt ở [reports/meas.rpt](reports/meas.rpt).

### Theo hệ số chuyển mạch mặc định

Báo cáo `report_power` của OpenSTA ở corner `nom`, ở 25 MHz ([reports/power_nom_ss.rpt](reports/power_nom_ss.rpt), [power_nom_tt.rpt](reports/power_nom_tt.rpt), [power_nom_ff.rpt](reports/power_nom_ff.rpt)). Hệ số chuyển mạch (switching activity) là giá trị mặc định của công cụ, không lấy từ mô phỏng, nên đây là số ước lượng.

| Corner | Internal | Switching | Leakage | **Tổng** | Trước | `main` |
|---|---|---|---|---|---|---|
| ss, 100 °C, 1.60 V | 157.3 µW | 46.5 µW | 4.91 µW | **208.7 µW** | 219.1 µW | 400.9 µW |
| tt, 25 °C, 1.80 V | 202.3 µW | 60.4 µW | 0.010 µW | **262.7 µW** | 273.8 µW | 495.9 µW |
| ff, −40 °C, 1.95 V | 234.4 µW | 72.3 µW | 0.014 µW | **306.7 µW** | 319.1 µW | 574.9 µW |

Phân bổ ở corner tt:

| Nhóm | Công suất | Tỉ lệ | Trước | `main` |
|---|---|---|---|---|
| Flip-flop (sequential) | 150.9 µW | 57.4% | 150.2 µW | 185.0 µW |
| Cây clock | 103.3 µW | 39.3% | 115.6 µW | 263.4 µW |
| Logic tổ hợp | 8.5 µW | 3.2% | 8.1 µW | 47.5 µW |

- Cell _1 giảm diện tích nhiều nhưng công suất ít đổi: phần lớn công suất nằm ở chân clock của flip-flop và cây clock, không ở logic tổ hợp. Cây clock nhỏ hơn (fanout 16) giảm 12 µW.
- Giảm tiếp cần clock gating cho các thanh ghi ít đổi (TXDATA, CFG, BAUD, IER, thanh ghi dịch SPI, RXDATA).
- Leakage chỉ đáng kể ở 100 °C (4.9 µW, khoảng 2.4%).
- IR drop: trung bình 5.3 µV, xấu nhất 35 µV, không đáng kể so với 1.8 V.

## Performance

### Slack theo corner (clock 40 ns)

| Corner | Setup WNS | Setup slack reg→reg | Hold slack | Skew (setup) |
|---|---|---|---|---|
| ss, 100 °C, 1.60 V | +22.88 ns | +32.87 ns | +0.69 ns | 0.36 ns |
| tt, 25 °C, 1.80 V | +23.27 ns | +36.35 ns | +0.23 ns | 0.32 ns |
| ff, −40 °C, 1.95 V | +23.43 ns | +37.59 ns | +0.059 ns | 0.29 ns |

Bảng trên lấy corner `max_*` cho setup và `min_*` cho hold. Bảng đủ 9 corner ở [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt).

- **Đường setup xấu nhất** vẫn là đường tổ hợp từ chân vào sang chân ra, `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Slack thấp hơn các đường khác vì SDC trừ đi 8 ns delay ngoài ở đầu vào và 8 ns ở đầu ra.
- **Hold** sát nhất ở corner ff (+0.059 ns); trước layout có 5 vi phạm hold (xấu nhất −0.023 ns), resizer chèn 24 buffer để sửa.
- Không có vi phạm max slew, max cap, max fanout (giới hạn fanout 16).

### Tần số tối đa

#### STA

[local/fmax.sh](local/fmax.sh) chạy OpenSTA trên chính layout này (netlist sau P&R, SPEF, SDC signoff), chỉ đổi chu kỳ clock, ở cả 9 corner. Chu kỳ nhỏ nhất được kiểm lại: tại P<sub>min</sub> slack ≥ 0, tại P<sub>min</sub> − 0.01 ns slack < 0; không có vi phạm min pulse width/min period. Kết quả đầy đủ ở [reports/fmax.rpt](reports/fmax.rpt). Bảng dưới lấy corner ký sinh xấu nhất (`max_*`) của mỗi corner cell:

| Corner | Đường reg→reg: P<sub>min</sub> | **Fmax lõi** | Mọi đường (delay ngoài 8 ns ở chân): P<sub>min</sub> | Fmax | Trước (reg→reg) |
|---|---|---|---|---|---|
| ss, 100 °C, 1.60 V | 7.14 ns | **140.1 MHz** | 17.13 ns | 58.4 MHz | 127.1 MHz |
| tt, 25 °C, 1.80 V | 3.65 ns | 274.0 MHz | 16.73 ns | 59.8 MHz | 259.7 MHz |
| ff, −40 °C, 1.95 V | 2.41 ns | 414.9 MHz | 16.58 ns | 60.3 MHz | 408.2 MHz |

- **Fmax lõi = 140.1 MHz** (corner xấu nhất). Ở 25 MHz thiết kế còn dư khoảng 5.6 lần. Đường reg→reg tới hạn ở ss: `pwdata[8]` (thanh ghi của cầu SPI→APB) → giải mã ghi APB → `u_uart.u_baud.acc[2]`.
- **Mọi đường:** giới hạn bởi đường tổ hợp `spi_cs_n` → `spi_miso` cộng 16 ns delay ngoài cố định của SDC (8 ns vào + 8 ns ra), nên con số 58 MHz phụ thuộc chủ yếu vào giả định delay ngoài, không phải tốc độ logic (logic trên đường đó khoảng 1.1–1.4 ns).
- **Harden lại ở tần số cao hơn** (11 lần thử trên config trước, chu kỳ 5.5–7.5 ns, có thử `SYNTH_STRATEGY DELAY 1/4` và cây clock mặc định): không lần nào đạt setup ở cả 9 corner; khi giữ cây clock nhỏ thì còn vi phạm hold ở corner ss. Lần tốt nhất (`DELAY 4`, cây clock mặc định, harden ở 6.5 ns) đo được 149.5 MHz ở ss nhưng diện tích cell 11 471 µm² (+39% so với bản này). Đường tới hạn khi đó là `paddr` → giải mã địa chỉ APB → `clr` → bộ sinh baud; muốn nhanh hơn phải sửa đường ghi APB trong RTL.
- **Baud tối đa** là f<sub>clk</sub>/16 (16 mẫu mỗi bit, D ≥ 1): 1 562 500 baud ở 25 MHz (đo bằng mô phỏng, xem [Bảng PPA](#bảng-ppa)), khoảng 8.75 Mbaud ở 140.1 MHz (lý thuyết, chưa mô phỏng ở tần số đó).

#### Kiểm bằng mô phỏng netlist + SDF

`bash pd/local/meas.sh <public-tests> fmax <corner> <chu kỳ>` chạy lockstep netlist sau P&R + SDF so với RTL `main` ([../dv/lockstep/tb_ls_fmax.sv](../dv/lockstep/tb_ls_fmax.sv)), 300 000 chu kỳ mỗi lần; chân vào đổi 1/4 chu kỳ sau sườn lên, đầu ra so trước sườn lên kế tiếp; tắt timing check ở tầng đầu `sync2`. Kết quả ở [reports/meas.rpt](reports/meas.rpt).

| SDF | Chu kỳ | Tần số | Sai khác ở chân ra | Vi phạm timing |
|---|---|---|---|---|
| max_ss_100C_1v60 | 7.20 ns | 138.9 MHz | 0 | 0 |
| max_ss_100C_1v60 | 7.00 ns | 142.9 MHz | 0 | 0 |
| max_ss_100C_1v60 | 6.60 / 6.20 / 5.80 ns | 151.5 / 161.3 / 172.4 MHz | 0 | 0 |
| max_ss_100C_1v60 | 5.60 ns | 178.6 MHz | 0 | 0 |
| max_ss_100C_1v60 | 5.40 ns | 185.2 MHz | 0 | 7 (`$removal` ở chân reset) |
| max_ss_100C_1v60 | 5.00 ns | 200.0 MHz | 0 | 26 |
| max_ss_100C_1v60 | 4.60 ns | 217.4 MHz | 1 543 | 33 |
| max_tt_025C_1v80 | 3.70 ns | 270.3 MHz | 0 | 0 |
| max_ff_n40C_1v95 | 2.45 ns | 408.2 MHz | 0 | 0 |

- Mô phỏng xác nhận Fmax của STA: ở 140 MHz (corner ss), 270 MHz (tt), 408 MHz (ff) netlist chạy đúng và không vi phạm timing.
- Mô phỏng còn chạy đúng tới 178.6 MHz ở ss, nhưng con số này không dùng làm Fmax: mô phỏng chỉ kiểm các đường được kích thích (300 000 chu kỳ có khoảng 25 lần ghi APB, nên hiếm khi đi qua đường tới hạn ghi APB → bộ sinh baud), và SDF không có derate ±5 % và uncertainty 0.25 ns như SDC. STA kiểm mọi đường nên 140.1 MHz là con số bảo đảm.
- Vi phạm đầu tiên (185 MHz) là `$removal` ở chân reset của flip-flop: testbench thả `rst_n` theo tỉ lệ chu kỳ nên khi chu kỳ ngắn, reset nhả quá sát sườn clock.

## Area

### Kích thước

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² (1 ô Tiny Tapeout) |
| Core | 16 493 µm² |
| Diện tích cell (standard cell, không tính filler) | 8 224 µm² |
| Mật độ (utilization) | 49.9% |
| Chiều dài dây sau route | 17 799 µm |

### Sau tổng hợp và sau P&R

| | Sau tổng hợp (Yosys) | Sau P&R |
|---|---|---|
| Số cell | 739 | 1 085 (gồm 225 tap; thêm 2 426 filler) |
| Diện tích cell | 7 052 µm² | 8 224 µm² (+16.6%) |
| Gate equivalent (NAND2_1 = 3.7536 µm²) | ~1 879 GE | ~2 116 GE (không tính tap) |
| Flip-flop | 146 (133 `dfrtp_1`, 13 `dfstp_2`) | 146 |

Trước: sau tổng hợp 641 cell, 8 264 µm² (133 `dfrtp_2`, 13 `dfstp_2`); sau P&R 1 008 cell, 9 373 µm². Số cell tăng vì cell _1 nhỏ nên ABC dùng nhiều cổng đơn giản hơn thay cho cổng phức.

### Phân bổ diện tích sau P&R

| Loại cell | Số lượng | Diện tích (µm²) | Tỉ lệ | Trước (µm²) | `main` (µm²) |
|---|---|---|---|---|---|
| Flip-flop | 146 | 3 669.8 | 44.6% | 3 836.2 | 4 070.2 |
| Logic tổ hợp | 571 | 3 374.5 | 41.0% | 4 344.2 | 5 043.6 |
| Buffer sửa timing (gồm 24 buffer hold) | 88 | 479.2 | 5.8% | 415.4 | 1 068.5 |
| Cây clock (19 buffer, 13 inverter) | 32 | 325.3 | 4.0% | 390.4 | 1 113.6 |
| Tap cell | 225 | 281.5 | 3.4% | 281.5 | 281.5 |
| Buffer, inverter và diode antenna khác | 23 | 93.8 | 1.1% | 105.1 | 98.8 |
| **Tổng** | **1 085** | **8 224.1** | **100%** | **9 372.7** | **11 676.2** |

Số trong [../syn/out/stat.txt](../syn/out/stat.txt) là của riêng module chấm điểm `apb_uart` (không có cầu SPI và wrapper TT), tổng hợp bằng `syn/synth.ys` vốn đã dùng cả cell _1: 564 cell, 5 483 µm², 107 flip-flop, chạy lại ngày 15/12/2026 bằng Yosys 0.62 và OpenSTA trong image LibreLane. `main` chạy cùng công cụ: 604 cell, 5 559 µm², 106 flip-flop. Thay đổi config lần 3 không ảnh hưởng `syn/`.

## Kiểm chứng sau layout

Lần chạy bằng `pd/local/run_pd.sh` cho netlist (`nl`, `pnl`) và `metrics.json` trùng từng byte với lần chạy thử đã kiểm chứng; SDF, SPEF, GDS chỉ khác dấu ngày giờ.

| Mục | Kết quả |
|---|---|
| Test cocotb của TT (4 test), RTL và netlist sau P&R (`pnl`, Icarus) | 4/4 PASS và 4/4 PASS |
| Tương đương hình thức RTL ↔ netlist sau P&R (Yosys `equiv_make`/`equiv_simple`/`equiv_induct`, [local/lec.ys](local/lec.ys)) | 167/167 điểm so khớp được chứng minh (mọi flip-flop và chân ra). Đối chứng: cấy lỗi `rem <= cur − 2` vào RTL thì phát hiện được |
| Suite `spi` của đội (25 test × seed 1, 7, 2026) trên netlist sau P&R (`nl`, Questa 10.7c, cell model `FUNCTIONAL`, `UNIT_DELAY=#1`) | 75/75 PASS |
| Lockstep netlist sau P&R so với RTL `main` (`dv/lockstep/tb_ls_tt.sv`, seed 1, 2, 3 × 1 triệu chu kỳ) | 0 sai khác, 0 chu kỳ có X ở chân ra |
| GLS có timing (SDF, `pd/local/gl_sdf.sh`) ở corner ss / tt / ff: suite `spi` (25 test, seed 1) | Không có lỗi chức năng (0 FAIL ở cả 3 corner). ss: 24 PASS; tt: 24 PASS; ff: 25/25 PASS. Test còn lại (SPI-14 ở ss và tt) chỉ báo assertion `ap_miso_idle` của `tt_checker`, giả định đường tổ hợp `cs_n → miso` không có delay (xem dưới). Bản 15/12: ss 0 PASS, tt và ff 24 PASS, cùng lý do |
| GLS có timing: lockstep netlist + SDF so với RTL `main`, 3 corner × seed 1, 2 × 1 triệu chu kỳ | 0 sai khác, 0 chu kỳ có X, 0 vi phạm setup/hold/recovery/removal (trừ tầng đầu `sync2`, nơi vi phạm là đúng bản chất vì nhận chân vào bất đồng bộ) |
| `TX-06`, `RX-20` (suite `plan`, `tb_top` nối `apb_uart`, RTL, Questa 10.7c) | PASS: baud tối đa D = 1 (f<sub>clk</sub>/16) và 921 600 baud ±2 % |
| `MEAS-BAUD` trên netlist sau P&R + SDF ở ss / tt / ff ([local/meas.sh](local/meas.sh)) | PASS ở cả 3 corner: BAUD = 0x0001, TX 64 ký tự (bit 640.01–640.09 ns), RX 96 ký tự ở 1 562 500 baud lệch −2/0/+2 %, 0 vi phạm timing |
| Lockstep netlist + SDF ở tần số cao (`tb_ls_fmax.sv`, 300 000 chu kỳ) | ss: 0 sai khác, 0 vi phạm tới 178.6 MHz (gồm 138.9, 142.9 MHz); tt 270.3 MHz, ff 408.2 MHz: 0 sai khác, 0 vi phạm |

Về hai assertion `ap_miso_idle` và `ap_miso_idle_at_cs_rise`: MISO = `miso_q & ~spi_cs_n` là cổng tổ hợp ra chân. Ví dụ ở SPI-14, corner tt (bản 15/12): `cs_n` lên ở 256 619.6 ns, sườn clock ở 256 620.0 ns, MISO về 0 ở khoảng 256 620.5 ns (0.8 ns sau `cs_n`). `ap_miso_idle` lấy mẫu ở sườn clock nên thấy MISO = 1; `ap_miso_idle_at_cs_rise` chỉ cho 1 ns, không đủ ở corner ss (khoảng 1.3 ns). Đây là giới hạn của assertion viết cho mô phỏng không delay, không phải lỗi mạch.

## Hướng tối ưu tiếp

- **Clock gating** cho các thanh ghi ít đổi (TXDATA, CFG, BAUD, IER, thanh ghi dịch SPI, RXDATA): flip-flop chiếm 57% công suất, phần lớn là công suất clock ở chân flip-flop.
- **Fmax:** đường giới hạn là đường ghi APB (`paddr`/`pwdata` → giải mã → `clr`/thanh ghi của bộ sinh baud); chỉ đổi config không vượt được khoảng 150 MHz.

## Nguồn số liệu

| Số liệu | File |
|---|---|
| Mọi chỉ số | [reports/metrics.csv](reports/metrics.csv) |
| Công suất (hệ số mặc định) | [reports/power_nom_ss.rpt](reports/power_nom_ss.rpt), [power_nom_tt.rpt](reports/power_nom_tt.rpt), [power_nom_ff.rpt](reports/power_nom_ff.rpt) |
| Timing | [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt), [reports/setup_max_ss.rpt](reports/setup_max_ss.rpt), [reports/hold_min_ff.rpt](reports/hold_min_ff.rpt) |
| Tần số tối đa | [reports/fmax.rpt](reports/fmax.rpt) (`bash pd/local/fmax.sh`); kiểm bằng mô phỏng trong [reports/meas.rpt](reports/meas.rpt) |
| Baud tối đa, công suất theo VCD | [reports/meas.rpt](reports/meas.rpt), `reports/power_vcd_*.rpt`, `reports/power_idle_nom_tt_025C_1v80.rpt` (`bash pd/local/meas.sh <public-tests> all`) |
| Diện tích sau tổng hợp | [reports/yosys_stat.rpt](reports/yosys_stat.rpt) |
| Phân bổ diện tích sau P&R | `design__instance__area__class:*` trong [reports/metrics.csv](reports/metrics.csv) |
| Các lần chạy thử cấu hình | chạy bằng `pd/local/run_pd.sh` sau khi đổi `config/config.json` |
