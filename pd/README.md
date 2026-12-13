# Kết quả physical design (RTL → GDS) — `tt_um_hust_apb_uart`

Kết quả harden wrapper Tiny Tapeout (`rtl/tt_um_hust_apb_uart.v` và các module con) trên sky130, ô **1×1**, clock **25 MHz** (40 ns).
Flow chạy trong repo `tt_um_hust_apb_uart` (template `ttsky-verilog-template`, LibreLane 3.0.17) ngày 13/12/2026.
RTL dùng khi harden giống hệt `rtl/` của repo này.

![Layout](out/layout.png)

Bảng PPA (công suất, tần số, diện tích) chi tiết ở [PPA.md](PPA.md).

## Tóm tắt signoff

| Mục | Kết quả |
|---|---|
| Setup, 9 corner | Đạt. WNS = 0, slack nhỏ nhất **+22.68 ns** (max_ss_100C_1v60) |
| Hold, 9 corner | Đạt. WNS = 0, slack nhỏ nhất **+0.105 ns** (min_ff_n40C_1v95) |
| Max slew / max cap | 0 / 0 |
| Max fanout | 15, đều là `clkbuf_leaf_*` của cây clock (fanout 11–13, giới hạn 10). Không phải tiêu chí loại của Tiny Tapeout |
| DRC (Magic) | 0 lỗi |
| LVS (Netgen) | `Circuits match uniquely` |
| Antenna | 0 net vi phạm |
| Test RTL (cocotb, 4 test) | 4/4 PASS |
| Test gate-level (netlist sau P&R) | 4/4 PASS |

## Diện tích và số cell

| | Giá trị |
|---|---|
| Die | 161.00 × 111.52 µm = 17 955 µm² |
| Core | 16 493 µm² |
| Sau tổng hợp (Yosys) | 840 cell, 11 166 µm², 215 flip-flop |
| Sau P&R, cell logic (không tính filler) | 1 411 cell, 13 519 µm², mật độ **82%** |
| Buffer sửa hold | 234 |
| Buffer sửa timing/slew | 308 |
| Buffer/inverter cây clock | 36 / 2 |
| Tap cell / filler | 225 / 990 |
| Chiều dài dây | 28 107 µm |

So với `syn/out/stat.txt` (6 297 µm², chỉ `apb_uart`), số ở đây lớn hơn vì có thêm cầu `spi2apb` và wrapper TT.

## Timing theo corner

Setup/hold slack nhỏ nhất (ns), trích từ [reports/sta_postpnr_summary.rpt](reports/sta_postpnr_summary.rpt):

| Corner | Setup | Hold | Skew (setup) |
|---|---|---|---|
| ss, 100 °C, 1.60 V | 22.68 | 0.88 | 0.33 |
| tt, 25 °C, 1.80 V | 23.19 | 0.32 | 0.30 |
| ff, −40 °C, 1.95 V | 23.38 | 0.105 | 0.28 |

- Đường setup xấu nhất là đường tổ hợp từ chân vào sang chân ra `ui_in[2]` (`spi_cs_n`) → `uo_out[2]` (`spi_miso`). Đường giữa hai flip-flop xấu nhất còn 29.29 ns.
- **Trước và sau layout:** trước layout ([reports/sta_prepnr_summary.rpt](reports/sta_prepnr_summary.rpt)) có 5 vi phạm hold ở corner ff (−0.021 ns) và 281 vi phạm max slew. Sau CTS, resizer chèn 234 buffer hold và sửa slew nên không còn vi phạm.
- Clock skew sau CTS khoảng 0.28–0.33 ns (setup), trước CTS coi là 0.

## Công suất

Corner tt_025C_1v80 ([reports/power_nom_tt.rpt](reports/power_nom_tt.rpt)): tổng **0.42 mW**. Flip-flop chiếm 55%, cây clock 37%, logic tổ hợp 7%; leakage khoảng 9 nW.
IR drop xấu nhất 31 µV.

## Cấu hình đã chỉnh

[config/config.json](config/config.json) thêm các biến sau so với template, để sửa khoảng 170 vi phạm max slew ở corner ss:

| Biến | Giá trị | Lý do |
|---|---|---|
| `EXTRA_EXCLUDED_CELLS` | `clkdlybuf4s*`, `dlygate4sd*`, `dlymetal6s*`, `buf_1`, `clkbuf_1` | OpenROAD chọn cell delay yếu làm buffer fanout |
| `RUN_POST_GRT_DESIGN_REPAIR` | 1 | Sửa slew/cap thêm một lần sau global routing, khi đã có ký sinh dây sát hơn |
| `DESIGN_REPAIR_MAX_SLEW_PCT` / `GRT_DESIGN_REPAIR_MAX_SLEW_PCT` | 40 / 30 | Tăng margin slew |

Các tham số khác giữ mặc định: `CLOCK_PERIOD` = 40, `PL_TARGET_DENSITY_PCT` = 60. Pinout nằm trong [config/info.yaml](config/info.yaml).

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

Chạy lại harden làm trong repo `tt_um_hust_apb_uart`, xem `HUONG_DAN_CHAY.md` ở đó.
