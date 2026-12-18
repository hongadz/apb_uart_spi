#!/bin/bash
# Đo Max baudrate, Fmax và công suất bằng mô phỏng netlist sau P&R có SDF (Questa 10.7c trên Windows) và OpenSTA
# (image LibreLane). Chạy trong Git Bash ở gốc repo, sau pd/local/run_pd.sh (cần SDF trong runs/wokwi/final):
#   bash pd/local/meas.sh <public-tests> all                 mọi phép đo song song, tóm tắt ở pd/local/out_meas/meas.rpt
#   bash pd/local/meas.sh <public-tests> compile
#   bash pd/local/meas.sh <public-tests> baud  <corner>                 test MEAS-BAUD ở 25 MHz
#   bash pd/local/meas.sh <public-tests> pwr   <corner> <MEAS-PWR|MEAS-IDLE> [us]   ghi VCD của DUT
#   bash pd/local/meas.sh <public-tests> fmax  <corner> <chu kỳ ns> [số chu kỳ]      lockstep netlist+SDF so với RTL
#   bash pd/local/meas.sh <public-tests> power <corner> <file vcd>       OpenSTA report_power với hoạt động từ VCD
# <public-tests>: thư mục của giảng viên đã chép dv/ đè lên (xem dv/README.md). Biến: FINAL (mặc định
# pd/local/out/proj/runs/wokwi/final), REF (RTL tham chiếu cho lockstep, mặc định main).
# Ghi chú:
# - MEAS-BAUD (dv/tb/spi/t_meas.sv): BAUD = 0x0001 (D = 1, f_pclk/16), 8N1 và 8E2; TX 32 ký tự mỗi dạng, đo độ rộng bit
#   trên chân tx; RX 16 ký tự mỗi mức lệch −2/0/+2 %, đọc qua SPI.
# - MEAS-PWR: RP2040 điều khiển qua SPI, UART phát và nhận liên tục ở 115 200 baud; MEAS-IDLE: chỉ clock chạy. VCD ghi
#   net và chân mọi cell của DUT ($dumpvars mức 2) để OpenSTA gán hoạt động cho mọi pin.
# - fmax: dv/lockstep/tb_ls_fmax.sv, chân vào đổi 1/4 chu kỳ sau sườn lên, so sánh trước sườn lên kế tiếp. Mô phỏng chỉ
#   phủ các đường được kích thích, nên dùng để xác nhận Fmax của STA (pd/local/fmax.sh), không thay cho STA.
# - Tắt timing check ở flip-flop tầng đầu của sync2 (nhận chân vào bất đồng bộ), như gl_sdf.sh.
# - Mỗi job dùng bản chép riêng của thư viện đã biên dịch: nhiều vsim cùng mở một thư viện trên Windows có thể lỗi
#   "Cannot open page file".
set -u
export MSYS_NO_PATHCONV=1
export PATH=/c/questasim64_10.7c/win64:$PATH
ROOT=$(git rev-parse --show-toplevel)
PT=$(cygpath -m "$(cd "$1" && pwd)"); shift
FINAL=$(cygpath -m "${FINAL:-$ROOT/pd/local/out/proj/runs/wokwi/final}")
REF=${REF:-main}
NL=$FINAL/nl/tt_um_hust_apb_uart.nl.v
CELLS="-suppress 2892 +define+SKY130_FD_SC_HD__LPFLOW_BLEEDER_1_V $ROOT/syn/lib/primitives.v $ROOT/syn/lib/sky130_fd_sc_hd.v"
SYNC=$(awk '/^ *sky130_fd_sc_hd__df[a-z]+_[0-9]+ /{inst=$2} /u_sync_[a-z]+\.s1 *\)/ && /\.Q\(/{print inst}' "$(cygpath -u "$NL")" | sort -u)
TV='\*\* Error: \$(setup|hold|recovery|removal|width|period)'
O=$(cygpath -m "$ROOT/pd/local/out_meas"); mkdir -p "$(cygpath -u "$O")"
IMG=ghcr.io/librelane/librelane:3.0.17
PDKV=/pdk/ciel/sky130/versions/8afc8346a57fe1ab7934ba5a6056ea8b43078e71
SELF=$(cygpath -m "$ROOT/pd/local/meas.sh")

case $1 in
compile)
  cd "$(cygpath -u "$O")"; rm -rf work lsf rtl_ref; mkdir rtl_ref
  for f in $(git -C "$ROOT" ls-tree --name-only "$REF" rtl/ | grep '\.v$'); do git -C "$ROOT" show "$REF:$f" > rtl_ref/$(basename $f); done
  mods=$(grep -h -oE '^module +[A-Za-z0-9_]+' rtl_ref/*.v | awk '{print $2}' | sort -u)
  for f in rtl_ref/*.v; do for m in $mods; do sed -i -E "s/\b$m\b/${m}_ref/g" "$f"; done; done
  vlib work > /dev/null; vlib lsf > /dev/null
  vlog -quiet -work work $CELLS "$NL" > vlog.log 2>&1 && (cd "$(cygpath -u "$PT")" && vlog -sv -quiet -work "$O/work" -f files_spi.f) >> vlog.log 2>&1 \
    && ! grep -qE '^\*\* Error' vlog.log || { tail vlog.log; exit 2; }
  vlog -quiet -work lsf $CELLS "$NL" > vlog_ls.log 2>&1 && vlog -sv -quiet -work lsf +incdir+"$ROOT/dv/lockstep" rtl_ref/*.v "$ROOT/dv/lockstep/tb_ls_fmax.sv" >> vlog_ls.log 2>&1 \
    && ! grep -qE '^\*\* Error' vlog_ls.log || { tail vlog_ls.log; exit 2; }
  echo "compiled" ;;
baud|pwr)
  c=$2; t=MEAS-BAUD; extra=""
  SDF="$FINAL/sdf/$c/tt_um_hust_apb_uart__$c.sdf"
  TC=""; for i in $SYNC; do TC="$TC tcheck_set {/tb_tt_top/dut/$i} OFF;"; done
  [ $1 = pwr ] && t=$3
  d="$O/${t}_$c"; rm -rf "$(cygpath -u "$d")"; mkdir -p "$(cygpath -u "$d")"; cd "$(cygpath -u "$d")"
  [ $1 = pwr ] && extra="+VCD=$d/$t.vcd +PWR_US=${4:-1000}"
  cp -r "$(cygpath -u "$O")/work" lib
  vsim -c -quiet -novopt -suppress 2685,2718,12110 +no_notifier -sdftyp /tb_tt_top/dut="$SDF" -lib "$d/lib" tb_tt_top +TEST=$t +SEED=1 $extra \
       -do "$TC onfinish stop; run -all; quit -f" > sim.log 2>&1
  echo "[$t $c] $(grep -E 'RESULT|^# (PASS|FAIL) ' sim.log | sed 's/^# //' | tr '\n' ' ') vi_pham_timing=$(grep -cE "$TV" sim.log) sdf=$(grep -c 'SDF Backannotation Successfully Completed' sim.log)" ;;
fmax)
  c=$2; p=$3; n=${4:-300000}
  SDF="$FINAL/sdf/$c/tt_um_hust_apb_uart__$c.sdf"
  TL=""; for i in $SYNC; do TL="$TL tcheck_set {/tb_ls_fmax/u_new/$i} OFF;"; done
  d="$O/fmax_${c}_$p"; rm -rf "$(cygpath -u "$d")"; mkdir -p "$(cygpath -u "$d")"; cd "$(cygpath -u "$d")"
  cp -r "$(cygpath -u "$O")/lsf" lib
  vsim -c -quiet -novopt -suppress 12110 +no_notifier -sdftyp /tb_ls_fmax/u_new="$SDF" -lib "$d/lib" -sv_seed 1 tb_ls_fmax +SEED=1 +CYCLES=$n \
       +HALF=$(python -c "print($p / 2)") -do "$TL run -all; quit -f" > sim.log 2>&1
  echo "[fmax $c T=$p ns $(python -c "print(f'{1000 / $p:.2f}')") MHz] $(grep -oE 'mismatches=[0-9]+ x_out=[0-9]+' sim.log) vi_pham_timing=$(grep -cE "$TV" sim.log) $(grep -oE 'LOCKSTEP_(PASS|FAIL)' sim.log) sdf=$(grep -c 'SDF Backannotation Successfully Completed' sim.log)" ;;
power)
  c=$2; v=$(cygpath -m "$3")
  docker run --rm -v "$(dirname "$FINAL"):/run" -v "$(dirname "$v"):/v" -v "$ROOT/pd/local:/s" -v ttpdk:/pdk \
      -e RUN=/run -e PDK=$PDKV -e CORNER=$c -e VCD=/v/$(basename "$v") $IMG \
      bash -c "tr -d '\r' < /s/power_vcd.tcl > /tmp/p.tcl && sta -no_splash -exit /tmp/p.tcl" 2>&1 | grep -v "black box" ;;
all)
  bash "$SELF" "$PT" compile || exit 2
  {
    for c in max_ss_100C_1v60 nom_tt_025C_1v80 min_ff_n40C_1v95; do bash "$SELF" "$PT" baud $c & done
    for c in nom_ss_100C_1v60 nom_tt_025C_1v80 nom_ff_n40C_1v95; do bash "$SELF" "$PT" pwr $c MEAS-PWR & done
    bash "$SELF" "$PT" pwr nom_tt_025C_1v80 MEAS-IDLE &
    for p in 7.20 7.00 6.60 6.20 5.80 5.60 5.40 5.00 4.60; do bash "$SELF" "$PT" fmax max_ss_100C_1v60 $p & done
    bash "$SELF" "$PT" fmax max_tt_025C_1v80 3.70 &
    bash "$SELF" "$PT" fmax max_ff_n40C_1v95 2.45 &
    wait
  } > "$(cygpath -u "$O")/sim.rpt"
  {
    for c in nom_ss_100C_1v60 nom_tt_025C_1v80 nom_ff_n40C_1v95; do
      bash "$SELF" "$PT" power $c "$O/MEAS-PWR_$c/MEAS-PWR.vcd" > "$(cygpath -u "$O")/power_vcd_$c.rpt" &
      bash "$SELF" "$PT" power $c "$O/MEAS-IDLE_nom_tt_025C_1v80/MEAS-IDLE.vcd" > "$(cygpath -u "$O")/power_idle_$c.rpt" &
    done
    wait
  }
  cd "$(cygpath -u "$O")"
  {
    echo "# pd/local/meas.sh all — $(date '+%d/%m/%Y'), netlist ${FINAL#$ROOT/}/nl, SDF ${FINAL#$ROOT/}/sdf"
    sort sim.rpt
    for f in power_vcd_*.rpt power_idle_*.rpt; do
      echo "[$f] $(grep -E '^(vcd|unannotated) ' $f | tr -s ' ' | tr '\n' ' ')$(awk '/^Total /{printf "total=%.4f mW", $5*1000}' $f)"
    done
  } > meas.rpt
  cat meas.rpt ;;
*) echo "lệnh không rõ: $1"; exit 2 ;;
esac
