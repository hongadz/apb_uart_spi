# Chạy lại physical design và mô phỏng gate-level trên Windows

Các script ở đây chạy lại harden `tt_um_hust_apb_uart` bằng LibreLane 3.0.17 trong Docker, giống lệnh `./tt/tt_tool.py --harden` của template Tiny Tapeout, và chạy các mô phỏng gate-level. Không cần WSL Ubuntu hay repo `tt_um_hust_apb_uart`.

Chạy lại `main` bằng cách này cho ra report và netlist trùng từng byte với bản đã lưu trong `pd/`.

| File | Vai trò |
|------|---------|
| `run_pd.sh` | tạo dự án TT từ một commit (`rtl/`, `pd/config/`, `pd/test/`), sinh config, harden, render `layout.png`, chạy test cocotb trên RTL và netlist sau P&R |
| `gen_cfg.py` | sinh `src/user_config.json` và `src/config_merged.json` như `tt_tool --create-user-config` (sky130A) |
| `run_cocotb.py` | chạy `pd/test` bằng `cocotb_tools.runner` + Icarus (image LibreLane không có `make`) |
| `render.py` | vẽ `layout.png` từ GDS bằng KLayout |
| `gl_questa.sh` | trên Windows: suite `spi` của đội (25 test × 3 seed) và lockstep netlist so với RTL tham chiếu, bằng Questa (cell model `FUNCTIONAL`, không timing) |
| `fmax.sh`, `fmax_sta.tcl` | đo tần số tối đa của layout bằng OpenSTA trong Docker (9 corner, chỉ đổi chu kỳ clock), ghi `pd/reports/fmax.rpt` |
| `lec.ys` | kiểm tra tương đương hình thức RTL ↔ netlist sau P&R bằng Yosys trong Docker |
| `gl_sdf.sh` | như trên nhưng có timing: netlist + SDF từng corner (mặc định ss, tt, ff), kiểm setup/hold mọi flip-flop trừ tầng đầu `sync2` |
| `meas.sh`, `power_vcd.tcl` | đo bằng mô phỏng netlist + SDF (Questa) và OpenSTA: baud tối đa (`MEAS-BAUD`), lockstep ở tần số cao (`tb_ls_fmax.sv`), công suất theo VCD (`MEAS-PWR`, `MEAS-IDLE`); tóm tắt `pd/local/out_meas/meas.rpt` |

## Cài một lần

1. **Docker Desktop** đang chạy. Kéo image (khoảng 7.5 GB):
   ```bash
   docker pull ghcr.io/librelane/librelane:3.0.17
   ```
2. **PDK sky130** (bản LibreLane 3.0.17 ghim, `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`) vào volume `ttpdk`:
   ```bash
   MSYS_NO_PATHCONV=1 docker run --rm -v ttpdk:/pdk ghcr.io/librelane/librelane:3.0.17 \
       ciel enable --pdk-root /pdk --pdk-family sky130 8afc8346a57fe1ab7934ba5a6056ea8b43078e71
   ```
   Nếu báo `CERTIFICATE_VERIFY_FAILED`: phần mềm diệt virus (máy của nhóm là **Avast Web/Mail Shield**) đang quét HTTPS nên container không tin chứng chỉ. Cách làm không cần tắt Avast: tải các gói trên Windows rồi giải nén vào volume.
   ```bash
   B=https://github.com/fossi-foundation/ciel-releases/releases/download/sky130-8afc8346a57fe1ab7934ba5a6056ea8b43078e71
   mkdir -p pdkdl && for f in common sky130_fd_io sky130_fd_pr sky130_fd_pr_reram sky130_fd_sc_hd sky130_fd_sc_hvl sky130_ml_xx_hd sky130_sram_macros; do
       curl -sL -o pdkdl/$f.tar.zst $B/$f.tar.zst; done
   MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)/pdkdl:/dl" -v ttpdk:/pdk ghcr.io/librelane/librelane:3.0.17 python3 -c "
   import os,tarfile,glob,zstandard
   vd='/pdk/ciel/sky130/versions/8afc8346a57fe1ab7934ba5a6056ea8b43078e71'
   for p in glob.glob('/dl/*.tar.zst'):
       with open(p,'rb') as fh, tarfile.open(fileobj=zstandard.ZstdDecompressor().stream_reader(fh),mode='r|') as tf:
           for m in tf:
               if m.isfile():
                   fp=os.path.join(vd,m.name); os.makedirs(os.path.dirname(fp),exist_ok=True)
                   open(fp,'wb').write(tf.extractfile(m).read())"
   MSYS_NO_PATHCONV=1 docker run --rm -v ttpdk:/pdk ghcr.io/librelane/librelane:3.0.17 \
       ciel enable --pdk-root /pdk --pdk-family sky130 8afc8346a57fe1ab7934ba5a6056ea8b43078e71
   ```
3. **cocotb** cho test TT (image không có, và `pip` trong container cũng gặp lỗi chứng chỉ ở trên): tải wheel trên Windows vào `pd/local/wheels/` (đã có trong `.gitignore`):
   ```bash
   python -m pip download -d pd/local/wheels --only-binary=:all: --platform manylinux2014_x86_64 \
       --python-version 3.13 cocotb==2.1.0 pytest==8.4.2
   ```

## Chạy

Tổng hợp và STA riêng của `apb_uart` (thư mục `syn/`, xem `HUONG_DAN_SYNTH_STA.md`) cũng chạy được trong image LibreLane, không cần cài Yosys/OpenSTA:

```bash
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W):/p" ghcr.io/librelane/librelane:3.0.17 \
    bash -c 'cd /p && tr -d "\r" < syn/run.sh > /tmp/run.sh && bash /tmp/run.sh'
```


Trong Git Bash, ở gốc repo:

```bash
REF=HEAD bash pd/local/run_pd.sh          # khoảng 2–3 phút trên máy 32 luồng
```

Kết quả ở `pd/local/out/proj/runs/wokwi/` (thư mục `final/` có `metrics.csv`, `gds`, `nl`, `pnl`, `sdf`, `spef`, …), ảnh `pd/local/out/proj/layout.png`, log test `cocotb_rtl.log`, `cocotb_gl.log`. Bảng tương ứng giữa file trong `pd/out`, `pd/reports` và bước của flow:

| File trong `pd/` | Lấy từ `runs/wokwi/` |
|---|---|
| `out/def/*.def`, `out/nl/*.nl.v`, `out/nl/*.pnl.v` | `53-openroad-fillinsertion/` |
| `out/gds/*.gds`, `reports/metrics.csv` | `final/gds/`, `final/metrics.csv` |
| `out/lef/*.lef` | `61-magic-writelef/` |
| `out/lib/<corner>/*.lib` | `56-openroad-stapostpnr/<corner>/` |
| `out/sdc/*.sdc` | `19-openroad-tapendcapinsertion/` |
| `reports/sta_postpnr_summary.rpt` | `56-openroad-stapostpnr/summary.rpt` |
| `reports/power_nom_ss.rpt`, `power_nom_ff.rpt` | `56-openroad-stapostpnr/{nom_ss_100C_1v60, nom_ff_n40C_1v95}/power.rpt` |
| `reports/fmax.rpt` | `bash pd/local/fmax.sh > pd/reports/fmax.rpt` |
| `reports/meas.rpt`, `power_vcd_<corner>.rpt`, `power_idle_nom_tt_025C_1v80.rpt` | `pd/local/out_meas/` sau `bash pd/local/meas.sh <public-tests> all` (dòng đầu `meas.rpt` đổi sang đường dẫn tương đối) |
| `reports/setup_max_ss.rpt`, `hold_min_ff.rpt`, `checks_max_ss.rpt`, `power_nom_tt.rpt` | `56-openroad-stapostpnr/{max_ss_100C_1v60/max.rpt, min_ff_n40C_1v95/min.rpt, max_ss_100C_1v60/checks.rpt, nom_tt_025C_1v80/power.rpt}` |
| `reports/sta_prepnr_summary.rpt` | `12-openroad-staprepnr/summary.rpt` |
| `reports/yosys_stat.rpt` | `06-yosys-synthesis/reports/stat.rpt` |
| `reports/drc.magic.rpt`, `lvs.netgen.rpt`, `manufacturability.rpt` | `63-magic-drc/reports/`, `67-netgen-lvs/reports/`, `73-misc-reportmanufacturability/` |

Đo baud tối đa, Fmax bằng mô phỏng và công suất theo VCD (sau `run_pd.sh`; cần Questa 10.7c và `public-tests/` đã chép `dv/` đè lên, khoảng 5 phút trên máy 32 luồng):

```bash
bash pd/local/meas.sh <public-tests> all                                  # mọi phép đo, chạy song song
bash pd/local/meas.sh <public-tests> fmax max_ss_100C_1v60 7.0             # một lần lockstep ở chu kỳ 7.0 ns
bash pd/local/meas.sh <public-tests> pwr nom_tt_025C_1v80 MEAS-PWR 1000    # VCD 1 ms, rồi:
bash pd/local/meas.sh <public-tests> power nom_tt_025C_1v80 pd/local/out_meas/MEAS-PWR_nom_tt_025C_1v80/MEAS-PWR.vcd
```

Mỗi job dùng bản chép riêng của thư viện đã biên dịch (nhiều `vsim` cùng mở một thư viện trên Windows có thể lỗi "Cannot open page file"). VCD tải liên tục 1 ms khoảng 170 MB mỗi corner.

Tần số tối đa và tương đương hình thức (sau `run_pd.sh`; dùng image LibreLane, không cần cài gì thêm):

```bash
bash pd/local/fmax.sh > pd/reports/fmax.rpt          # khoảng 4 phút
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)/rtl:/rtl" -v "$(pwd -W)/syn/lib:/lib" -v "$(pwd -W)/pd/out/nl:/nl" \
    -v "$(pwd -W)/pd/local:/s" ghcr.io/librelane/librelane:3.0.17 yosys -l /tmp/lec.log /s/lec.ys | grep -E "Of those|ERROR"
```

Mô phỏng gate-level bằng Questa (cần thư mục `public-tests/` của giảng viên đã chép `dv/` đè lên, xem `dv/README.md`):

```bash
export PATH="/c/questasim64_10.7c/win64:$PATH"
bash pd/local/gl_questa.sh <đường dẫn tới public-tests>                       # netlist pd/out/nl, so với RTL main
NL=pd/local/out/proj/runs/wokwi/final/nl/tt_um_hust_apb_uart.nl.v REF=main bash pd/local/gl_questa.sh <public-tests>
```

Có timing (SDF, cần chạy `run_pd.sh` trước vì SDF không lưu trong `pd/out`):

```bash
bash pd/local/gl_sdf.sh <đường dẫn tới public-tests>      # ss, tt, ff; khoảng 30 phút
CORNERS="nom_tt_025C_1v80" SEEDS="1" bash pd/local/gl_sdf.sh <public-tests>
```

Cột `MISO_DELAY` đếm các test chỉ báo hai assertion `ap_miso_idle*` (giả định cổng `cs_n → miso` không delay, xem `pd/PPA.md`). Kết quả ở `pd/local/out_sdf/`.

Dùng netlist `nl` (không có chân nguồn) vì `tb_tt_top` nối thẳng vào cổng của wrapper. Cell model `FUNCTIONAL` lấy từ `syn/lib/` (đặt `CELLS=` để dùng bản trong PDK). Kết quả ở `pd/local/out_gl/`.
