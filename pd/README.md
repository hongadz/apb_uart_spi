# Kết quả physical design (RTL → GDS) — `tt_um_hust_apb_uart`

Kết quả harden wrapper Tiny Tapeout (`rtl/tt_um_hust_apb_uart.v` và các module con) trên sky130, ô **1×1**, clock **25 MHz** (40 ns).
Flow chạy ngày 15/12/2026 với RTL của nhánh `opt/rtl-area-v2`, nay đã gộp vào `main` (lần tối ưu diện tích thứ hai, mọi flip-flop reset theo `presetn`) và `config.json` đã tối ưu (cây clock, hold margin, mật độ, synth; xem mục Cấu hình đã chỉnh), bằng image Docker `ghcr.io/librelane/librelane:3.0.17`, PDK sky130 `8afc8346…` (bản LibreLane 3.0.17 ghim) và `config.json`/`info.yaml` trong `config/`, giống lệnh `./tt/tt_tool.py --harden` của template `ttsky-verilog-template`. Cách chạy lại trên Windows ở [local/README.md](local/README.md).
Trong tài liệu này, "`main`" ở các số so sánh là `main` trước khi gộp nhánh đó (commit `8ac26b7`), không phải `main` hiện tại. Bản đó chạy lại bằng cùng cách cho ra report và netlist trùng từng byte với bản đã lưu, nên số "trước" ở đây so sánh được trực tiếp.
RTL dùng khi harden giống hệt `rtl/` của repo này (thêm `` `default_nettype none `` như trong `src/` của repo TT).

![Layout](out/layout.png)

Bảng PPA (công suất, tần số, diện tích) chi tiết ở [PPA.md](PPA.md).

## Tóm tắt signoff

| Mục | Kết quả |
|---|---|
| Setup, 9 corner | Đạt. WNS = 0, slack nhỏ nhất **+22.65 ns** (max_ss_100C_1v60) |
| Hold, 9 corner | Đạt. WNS = 0, slack nhỏ nhất **+0.056 ns** (min_ff_n40C_1v95) |
| Max slew / max cap | 0 / 0 |
| Max fanout | 1, ở gốc cây clock `clkbuf_0_clk` (fanout 16, giới hạn 10). Không phải tiêu chí loại của Tiny Tapeout |
| DRC (Magic) | 0 lỗi |
| LVS (Netgen) | `Circuits match uniquely` |
| Antenna | 0 net vi phạm |
| Test RTL (cocotb, 4 test) | 4/4 PASS |
| Test gate-level (netlist sau P&R, cocotb + Icarus) | 4/4 PASS |
| Suite `spi` của đội trên netlist sau P&R (Questa 10.7c, 25 test × 3 seed) | 75/75 PASS |
| Lockstep netlist sau P&R so với RTL `main` (`dv/lockstep/tb_ls_tt.sv`, 3 seed × 1 triệu chu kỳ) | 0 sai khác, 0 chu kỳ có X ở chân ra |
| GLS có timing (SDF) ở ss / tt / ff: suite `spi` và lockstep (`local/gl_sdf.sh`) | Không lỗi chức năng; lockstep 0 sai khác, 0 X, 0 vi phạm timing ngoài tầng đầu `sync2`. Chi tiết và giải thích hai assertion MISO ở [PPA.md](PPA.md) |

## Diện tích và số cell

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² |
| Core | 16 493 µm² |
| Sau tổng hợp (Yosys) | 641 cell, 8 264 µm², 146 flip-flop, đều có reset (`main`: 750 cell, 9 194 µm², 161 flip-flop; trước lần tối ưu đầu: 840 cell, 11 166 µm², 215 flip-flop) |
| Sau P&R, cell logic (không tính filler) | 1 008 cell, 9 373 µm², mật độ **56.8%** (`main`: 1 244 cell, 11 676 µm², 70.8%; trước lần tối ưu đầu: 1 411 cell, 13 519 µm², 82%) |
| Buffer sửa hold | 26 (`main`: 153) |
| Buffer sửa timing/slew | 78 (gồm 26 buffer hold) |
| Buffer/inverter cây clock | 63 / 0 (33 `clkbuf_2`, 30 `clkbuf_4`; 390 µm², `main`: 1 114 µm²) |
| Tap cell / filler | 225 / 2 111 |
| Chiều dài dây | 19 136 µm |

Số ở đây lớn hơn `syn/out/stat.txt` (chỉ `apb_uart`) vì có thêm cầu `spi2apb` và wrapper TT. `syn/out/stat.txt`: 5 483 µm², 107 flip-flop (chạy lại ngày 15/12/2026; `main`: 5 559 µm²).

## Timing theo corner

Setup/hold slack nhỏ nhất (ns), trích từ [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt):

| Corner | Setup | Hold | Skew (setup) |
|---|---|---|---|
| ss, 100 °C, 1.60 V | 22.65 | 0.67 | 0.37 |
| tt, 25 °C, 1.80 V | 23.17 | 0.23 | 0.32 |
| ff, −40 °C, 1.95 V | 23.37 | 0.056 | 0.30 |

- Đường setup xấu nhất là đường tổ hợp từ chân vào sang chân ra `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Đường giữa hai flip-flop xấu nhất còn 32.14 ns (`main`: 28.58 ns).
- **Trước và sau layout:** trước layout ([reports/sta_prepnr_summary.rpt](reports/sta_prepnr_summary.rpt)) có 5 vi phạm hold ở corner ff (−0.021 ns), 180 vi phạm max slew và 1 vi phạm max cap. Sau CTS, resizer chèn 26 buffer hold và sửa slew nên không còn vi phạm.
- Clock skew sau CTS khoảng 0.30–0.37 ns (setup), trước CTS coi là 0. Gốc cây clock (`clkbuf_0_clk`, `clkbuf_2`, 16 tải) có slew 0.66 ns ở corner ss, dưới giới hạn 0.75 ns; muốn biên lớn hơn thì đổi `CTS_ROOT_BUFFER` sang `clkbuf_4` (xem [PPA.md](PPA.md)).

## Công suất

Corner tt_025C_1v80 ([reports/power_nom_tt.rpt](reports/power_nom_tt.rpt)): tổng **0.27 mW** (`main`: 0.50 mW). Flip-flop chiếm 55%, cây clock 42%, logic tổ hợp 3%; leakage khoảng 10 nW.
Cây clock giảm từ 263 xuống 116 µW nhờ dùng buffer clock nhỏ; xem [PPA.md](PPA.md).
IR drop xấu nhất 23 µV.

## Cấu hình đã chỉnh

[config/config.json](config/config.json) thêm các biến sau so với template. Nhóm thứ nhất sửa khoảng 170 vi phạm max slew ở corner ss:

| Biến | Giá trị | Lý do |
|---|---|---|
| `EXTRA_EXCLUDED_CELLS` | `clkdlybuf4s*`, `dlygate4sd*`, `dlymetal6s*`, `buf_1`, `clkbuf_1` | OpenROAD chọn cell delay yếu làm buffer fanout |
| `RUN_POST_GRT_DESIGN_REPAIR` | 1 | Sửa slew/cap thêm một lần sau global routing, khi đã có ký sinh dây sát hơn |
| `DESIGN_REPAIR_MAX_SLEW_PCT` / `GRT_DESIGN_REPAIR_MAX_SLEW_PCT` | 40 / 30 | Tăng margin slew |

Nhóm thứ hai giảm diện tích và công suất (chọn từ 22 lần chạy thử, bảng ở [PPA.md](PPA.md)):

| Biến | Giá trị | Lý do |
|---|---|---|
| `CTS_ROOT_BUFFER` | `clkbuf_2` (mặc định `clkbuf_16`) | Với mặc định, CTS dựng 33 `clkbuf_16` cho 146 flip-flop, cây clock chiếm 59% công suất |
| `CTS_CLK_BUFFERS` | `clkbuf_4`, `clkbuf_2` (mặc định thêm `clkbuf_8`) | Như trên |
| `PL_RESIZER_HOLD_SLACK_MARGIN` / `GRT_RESIZER_HOLD_SLACK_MARGIN` | 0.05 / 0.02 (template 0.1 / 0.05) | Margin lớn sinh khoảng 100 buffer hold thừa; hold slack cuối vẫn ≥ +0.056 ns |
| `PL_TARGET_DENSITY_PCT` | 75 (template 60) | Dây ngắn hơn |
| `SYNTH_STRATEGY` | `AREA 2` (mặc định `AREA 0`) | Logic tổ hợp nhỏ hơn một chút |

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
| `config/` | `config.json` (LibreLane) và `info.yaml` (Tiny Tapeout) |
| `out/layout.png` | Ảnh layout |
| `reports/metrics.csv` | Toàn bộ chỉ số của flow |
| `reports/sta_prepnr_summary.rpt`, `sta_postpnr_summary.rpt` | Bảng STA trước và sau layout |
| `reports/setup_max_ss.rpt`, `hold_min_ff.rpt` | 5 đường setup/hold xấu nhất ở corner tệ nhất |
| `reports/checks_max_ss.rpt` | Vi phạm slew/cap/fanout |
| `reports/power_nom_tt.rpt` | Công suất |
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
