# Kết quả physical design (RTL → GDS) — `tt_um_hust_apb_uart`

Kết quả harden wrapper Tiny Tapeout (`rtl/tt_um_hust_apb_uart.v` và các module con) trên sky130, ô **1×1**, clock **25 MHz** (40 ns).
Flow chạy ngày 18/12/2026 với RTL của `main` (lần tối ưu diện tích thứ hai từ nhánh `opt/rtl-area-v2`, đã gộp; mọi flip-flop reset theo `presetn`) và `config.json` tối ưu lần 3 (cây clock, hold margin, mật độ, cho phép cell cỡ _1 khi tổng hợp, giới hạn fanout/slew; xem mục Cấu hình đã chỉnh), bằng image Docker `ghcr.io/librelane/librelane:3.0.17`, PDK sky130 `8afc8346…` (bản LibreLane 3.0.17 ghim) và `config.json`/`info.yaml` trong `config/`, giống lệnh `./tt/tt_tool.py --harden` của template `ttsky-verilog-template`. Cách chạy lại trên Windows ở [local/README.md](local/README.md).
Trong tài liệu này, "`main`" ở các số so sánh là `main` trước khi gộp nhánh đó (commit `8ac26b7`), không phải `main` hiện tại. Bản đó chạy lại bằng cùng cách cho ra report và netlist trùng từng byte với bản đã lưu, nên số "trước" ở đây so sánh được trực tiếp.
RTL dùng khi harden giống hệt `rtl/` của repo này (thêm `` `default_nettype none `` như trong `src/` của repo TT).

![Layout](out/layout.png)

Bảng PPA (công suất, tần số, diện tích) chi tiết ở [PPA.md](PPA.md).

## Tóm tắt signoff

| Mục | Kết quả |
|---|---|
| Setup, 9 corner | Đạt. WNS = 0, slack nhỏ nhất **+22.88 ns** (max_ss_100C_1v60) |
| Hold, 9 corner | Đạt. WNS = 0, slack nhỏ nhất **+0.059 ns** (min_ff_n40C_1v95) |
| Max slew / max cap | 0 / 0 |
| Max fanout | 0 (giới hạn 16) |
| DRC (Magic) | 0 lỗi |
| LVS (Netgen) | `Circuits match uniquely` |
| Antenna | 0 net vi phạm |
| Test RTL (cocotb, 4 test) | 4/4 PASS |
| Test gate-level (netlist sau P&R, cocotb + Icarus) | 4/4 PASS |
| Suite `spi` của đội trên netlist sau P&R (Questa 10.7c, 25 test × 3 seed) | 75/75 PASS |
| Lockstep netlist sau P&R so với RTL `main` (`dv/lockstep/tb_ls_tt.sv`, 3 seed × 1 triệu chu kỳ) | 0 sai khác, 0 chu kỳ có X ở chân ra |
| Tương đương hình thức RTL ↔ netlist sau P&R (Yosys, [local/lec.ys](local/lec.ys)) | 167/167 điểm (mọi flip-flop và chân ra) được chứng minh |
| GLS có timing (SDF) ở ss / tt / ff: suite `spi` và lockstep (`local/gl_sdf.sh`) | Không lỗi chức năng: `spi` 24 / 24 / 25 PASS, test còn lại (SPI-14) chỉ báo assertion MISO giả định không delay; lockstep 0 sai khác, 0 X, 0 vi phạm timing ngoài tầng đầu `sync2`. Chi tiết ở [PPA.md](PPA.md#kiểm-chứng-sau-layout) |
| Baud tối đa trên netlist + SDF ở ss / tt / ff (`MEAS-BAUD`, `local/meas.sh`) | PASS: BAUD = 0x0001 (1 562 500 baud), bit trên chân `tx` 640.01–640.09 ns, RX đúng ở lệch ±2 % |
| Lockstep netlist + SDF ở tần số cao (`dv/lockstep/tb_ls_fmax.sv`) | ss: 0 sai khác, 0 vi phạm ở 138.9 và 142.9 MHz (và tới 178.6 MHz); tt 270.3 MHz, ff 408.2 MHz đạt |

## Diện tích và số cell

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² |
| Core | 16 493 µm² |
| Sau tổng hợp (Yosys) | 739 cell, 7 052 µm², 146 flip-flop, đều có reset (bản 15/12, chỉ cell _2: 641 cell, 8 264 µm²; `main`: 750 cell, 9 194 µm², 161 flip-flop; trước lần tối ưu đầu: 840 cell, 11 166 µm², 215 flip-flop) |
| Sau P&R, standard cell (không tính filler) | 1 085 cell, **8 224 µm²**, mật độ **49.9%** (bản 15/12: 1 008 cell, 9 373 µm², 56.8%; `main`: 1 244 cell, 11 676 µm², 70.8%; trước lần tối ưu đầu: 1 411 cell, 13 519 µm², 82%) |
| Buffer sửa hold | 24 (`main`: 153) |
| Buffer sửa timing/slew | 88 (gồm 24 buffer hold), 479 µm² |
| Cây clock | 19 buffer + 13 inverter, 325 µm² (gốc `clkbuf_2` kéo 16 `clkbuf_4`; bản 15/12: 390 µm², `main`: 1 114 µm²) |
| Tap cell / filler | 225 / 2 426 |
| Chiều dài dây | 17 799 µm |

Số ở đây lớn hơn `syn/out/stat.txt` (chỉ `apb_uart`) vì có thêm cầu `spi2apb` và wrapper TT. `syn/out/stat.txt`: 5 483 µm², 107 flip-flop (chạy lại ngày 15/12/2026; `main`: 5 559 µm²).

## Timing theo corner

Setup/hold slack nhỏ nhất (ns), trích từ [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt):

| Corner | Setup | Hold | Skew (setup) |
|---|---|---|---|
| ss, 100 °C, 1.60 V | 22.88 | 0.69 | 0.36 |
| tt, 25 °C, 1.80 V | 23.27 | 0.23 | 0.32 |
| ff, −40 °C, 1.95 V | 23.43 | 0.059 | 0.29 |

- Đường setup xấu nhất là đường tổ hợp từ chân vào sang chân ra `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Đường giữa hai flip-flop xấu nhất còn 32.87 ns (`main`: 28.58 ns).
- **Tần số tối đa** đo bằng STA trên layout này ([local/fmax.sh](local/fmax.sh), [reports/fmax.rpt](reports/fmax.rpt)): **140.1 MHz** cho đường flip-flop → flip-flop ở corner xấu nhất (max_ss_100C_1v60), 274.0 MHz ở tt, 414.9 MHz ở ff. Tính cả chân vào/ra với 8 ns delay ngoài của SDC: 58.4 MHz. Chi tiết ở [PPA.md](PPA.md#tần-số-tối-đa-đo-bằng-sta).
- **Trước và sau layout:** trước layout ([reports/sta_prepnr_summary.rpt](reports/sta_prepnr_summary.rpt)) có 5 vi phạm hold ở corner ff (−0.023 ns), 355 vi phạm max slew và 3 vi phạm max cap ở corner ss. Sau CTS, resizer chèn 24 buffer hold và sửa slew nên không còn vi phạm.
- Clock skew sau CTS khoảng 0.29–0.36 ns (setup), trước CTS coi là 0. Gốc cây clock (`clkbuf_0_clk`, `clkbuf_2`, 16 tải) có slew 0.69 ns ở corner ss, dưới giới hạn 0.75 ns; muốn biên lớn hơn thì đổi `CTS_ROOT_BUFFER` sang `clkbuf_4` (xem [PPA.md](PPA.md)).

## Công suất

Ở 25 MHz, hoạt động của mọi pin lấy từ VCD của mô phỏng netlist + SDF ở chính corner đó (RP2040 điều khiển qua SPI, UART phát và nhận liên tục ở 115 200 baud, cửa sổ 1 ms; `local/meas.sh`): **ss 211.8 µW**, **tt 266.3 µW**, **ff 311.2 µW** ([reports/meas.rpt](reports/meas.rpt), `reports/power_vcd_*.rpt`). Khi rảnh: 208.9 / 262.6 / 306.6 µW.

Ở 25 MHz, corner `nom`, hệ số chuyển mạch mặc định của OpenSTA: **ss 208.7 µW**, **tt 262.7 µW**, **ff 306.7 µW** ([reports/power_nom_ss.rpt](reports/power_nom_ss.rpt), [power_nom_tt.rpt](reports/power_nom_tt.rpt), [power_nom_ff.rpt](reports/power_nom_ff.rpt); bản 15/12: 219.1 / 273.8 / 319.1 µW; `main` tt: 495.9 µW).
Ở tt: flip-flop chiếm 57%, cây clock 39%, logic tổ hợp 3%; leakage khoảng 10 nW. Cây clock giảm từ 263 (`main`) xuống 103 µW nhờ dùng buffer clock nhỏ; xem [PPA.md](PPA.md).
IR drop xấu nhất 35 µV.

## Cấu hình đã chỉnh

[config/config.json](config/config.json) thêm các biến sau so với template. Nhóm thứ nhất sửa khoảng 170 vi phạm max slew ở corner ss:

| Biến | Giá trị | Lý do |
|---|---|---|
| `EXTRA_EXCLUDED_CELLS` | `clkdlybuf4s*`, `dlygate4sd*`, `dlymetal6s*`, `buf_1`, `clkbuf_1` | OpenROAD chọn cell delay yếu làm buffer fanout |
| `RUN_POST_GRT_DESIGN_REPAIR` | 1 | Sửa slew/cap thêm một lần sau global routing, khi đã có ký sinh dây sát hơn |
| `DESIGN_REPAIR_MAX_SLEW_PCT` / `GRT_DESIGN_REPAIR_MAX_SLEW_PCT` | 30 / 20 | Tăng margin slew (lần 2 đặt 40 / 30; lần 3 hạ xuống 30 / 20 để bớt buffer, vẫn 0 vi phạm) |

Nhóm thứ hai giảm diện tích và công suất (chọn từ 22 lần chạy thử, bảng ở [PPA.md](PPA.md)):

| Biến | Giá trị | Lý do |
|---|---|---|
| `CTS_ROOT_BUFFER` | `clkbuf_2` (mặc định `clkbuf_16`) | Với mặc định, CTS dựng 33 `clkbuf_16` cho 146 flip-flop, cây clock chiếm 59% công suất |
| `CTS_CLK_BUFFERS` | `clkbuf_4`, `clkbuf_2` (mặc định thêm `clkbuf_8`) | Như trên |
| `PL_RESIZER_HOLD_SLACK_MARGIN` / `GRT_RESIZER_HOLD_SLACK_MARGIN` | 0.05 / 0.02 (template 0.1 / 0.05) | Margin lớn sinh khoảng 100 buffer hold thừa; hold slack cuối vẫn ≥ +0.059 ns |
| `PL_TARGET_DENSITY_PCT` | 75 (template 60) | Dây ngắn hơn |
| `SYNTH_STRATEGY` | `AREA 0` (lần 2 đặt `AREA 2`) | Với cell _1 (nhóm thứ ba), `AREA 0` nhỏ hơn và không để lại vi phạm slew |

Nhóm thứ ba cho phép tổng hợp dùng cell cỡ _1 (diện tích cell 9 373 → 8 224 µm², chọn từ 11 lần chạy, bảng ở [PPA.md](PPA.md)):

| Biến | Giá trị | Lý do |
|---|---|---|
| `SYNTH_EXCLUDED_CELL_FILE` | `dir::no_synth_area.cells` (mặc định `no_synth.cells` của PDK) | File của PDK loại mọi cell _1 khỏi tổng hợp. [config/no_synth_area.cells](config/no_synth_area.cells) là file đó bỏ đi các cổng logic và flip-flop cỡ _1 (cùng `mux2i_1`, `maj3_1`); cell clock, delay, latch, scan, tristate vẫn bị loại. Khi chép sang repo TT, đặt file này vào `src/` cạnh `config.json` |
| `MAX_FANOUT_CONSTRAINT` | 16 (mặc định 10) | Ít buffer fanout, cây clock nhỏ hơn. Tiny Tapeout không kiểm fanout |

`CLOCK_PERIOD` giữ 40. Pinout nằm trong [config/info.yaml](config/info.yaml).

## Nội dung thư mục

### Các loại file của flow

| File | Nội dung | Dùng ở đâu | Đường dẫn |
|---|---|---|---|
| PDK | Bộ quy tắc và mô hình của nhà máy (sky130A, thư viện `sky130_fd_sc_hd`) | Toàn bộ flow | `~/.ciel/ciel/sky130/versions/<hash>/sky130A/` (không chép) |
| `.lib` (Liberty) của cell | Timing, công suất, chức năng cell theo corner | Tổng hợp, STA | [../syn/lib/](../syn/lib/) (ss, tt, ff; giống hệt file trong PDK) |
| `.lib` của macro | Mô hình timing của cả khối `tt_um_hust_apb_uart`, 9 corner | STA ở cấp trên | `out/lib/<corner>/` |
| Tech LEF | Lớp kim loại, via, độ rộng, khoảng cách | PnR | `pdk/sky130_fd_sc_hd__{min,nom,max}.tlef` |
| Cell LEF | Kích thước, vị trí chân của cell | PnR | `pdk/sky130_fd_sc_hd.lef` |
| LEF của macro | Kích thước, vị trí chân của khối đã harden | Đặt macro ở cấp trên | `out/lef/tt_um_hust_apb_uart.lef` |
| `.sdc` | Ràng buộc timing (clock 40 ns, delay vào/ra, tải) | Tổng hợp, PnR, STA | `out/sdc/tt_um_hust_apb_uart.sdc` |
| `.v` netlist | Mạch dạng các cell nối với nhau | Sau tổng hợp, sau P&R | `out/nl/tt_um_hust_apb_uart.nl.v` (có cell P&R, không chân nguồn), `out/nl/tt_um_hust_apb_uart.pnl.v` (có chân nguồn, dùng cho GLS) |
| `.def` / `.odb` | Trạng thái layout (vị trí cell, dây) | Trong PnR | `out/def/tt_um_hust_apb_uart.def`, `out/odb/tt_um_hust_apb_uart.odb` |
| `.spef` | R, C ký sinh của dây, 3 góc min/nom/max | STA sau layout | `out/spef/<min\|nom\|max>/` |
| `.sdf` | Delay thực của cell và dây, 9 corner | GLS có timing | `out/sdf/<corner>/` |
| `.gds` | Layout cuối cùng | Gửi sản xuất | `out/gds/tt_um_hust_apb_uart.gds` |

Tên corner có dạng `<min|nom|max>_<process>_<nhiệt độ>_<điện áp>`, ví dụ `max_ss_100C_1v60`: phần đầu là góc ký sinh (SPEF), phần sau là góc cell (Liberty).

### Còn lại

| Đường dẫn | Nội dung |
|---|---|
| `config/` | `config.json` (LibreLane), `no_synth_area.cells` (danh sách cell không dùng khi tổng hợp) và `info.yaml` (Tiny Tapeout) |
| `out/layout.png` | Ảnh layout |
| `reports/metrics.csv` | Toàn bộ chỉ số của flow |
| `reports/sta_prepnr_summary.rpt`, `sta_postpnr_summary.rpt` | Bảng STA trước và sau layout |
| `reports/setup_max_ss.rpt`, `hold_min_ff.rpt` | 5 đường setup/hold xấu nhất ở corner tệ nhất |
| `reports/checks_max_ss.rpt` | Vi phạm slew/cap/fanout |
| `reports/power_nom_ss.rpt`, `power_nom_tt.rpt`, `power_nom_ff.rpt` | Công suất ở 3 corner (25 MHz) |
| `reports/fmax.rpt` | Tần số tối đa đo bằng STA ở 9 corner (`local/fmax.sh`) |
| `reports/meas.rpt`, `power_vcd_*.rpt`, `power_idle_nom_tt_025C_1v80.rpt` | Đo bằng mô phỏng netlist + SDF (`local/meas.sh`): baud tối đa, lockstep ở tần số cao, công suất theo VCD |
| `reports/yosys_stat.rpt` | Thống kê cell sau tổng hợp |
| `reports/drc.magic.rpt`, `lvs.netgen.rpt`, `manufacturability.rpt` | DRC, LVS, tổng kết antenna/DRC/LVS |
| `test/` | Testbench cocotb của Tiny Tapeout, đã trỏ tới `../../rtl` |

## Chạy lại test

Cần cocotb và Icarus (môi trường `~/ttsetup`).

```bash
cd pd/test
make                                    # RTL
cp ../out/nl/tt_um_hust_apb_uart.pnl.v gate_level_netlist.v
make clean
make GATES=yes PDK_ROOT=$(ls -d ~/.ciel/ciel/sky130/versions/*/ | head -1)
```

Chạy lại harden làm trong repo `tt_um_hust_apb_uart`, xem `HUONG_DAN_CHAY.md` ở đó. Lưu ý `info.yaml` của repo đó hiện đặt `tiles: "1x2"`; kết quả ở đây chạy với `1x1`.
