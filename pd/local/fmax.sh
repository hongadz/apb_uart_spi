#!/bin/bash
# Đo tần số tối đa của layout đã harden bằng OpenSTA trong image LibreLane: netlist sau P&R + SPEF + SDC signoff,
# chỉ đổi chu kỳ clock. Với từng corner trong 9 corner:
#   - r2r: chu kỳ nhỏ nhất để mọi đường flip-flop → flip-flop đạt setup (Fmax của lõi)
#   - all: chu kỳ nhỏ nhất để mọi đường đạt setup, kể cả chân vào/ra với delay ngoài giữ nguyên như SDC (8 ns)
# Chu kỳ tìm được được kiểm lại bằng STA: tại Pmin slack ≥ 0, tại Pmin − 0.01 ns slack < 0.
# Chạy trong Git Bash ở gốc repo (sau pd/local/run_pd.sh):
#   bash pd/local/fmax.sh [RUN=pd/local/out/proj/runs/wokwi] > pd/reports/fmax.rpt
set -u
if [ -z "${INSIDE:-}" ]; then
    export MSYS_NO_PATHCONV=1
    ROOT=$(git rev-parse --show-toplevel)
    RUN=${RUN:-$ROOT/pd/local/out/proj/runs/wokwi}
    exec docker run --rm -e INSIDE=1 -v "$(cd "$RUN" && pwd -W):/run" -v "$ROOT/pd/local:/s" -v ttpdk:/pdk \
        -e RUN=/run -e PDK=/pdk/ciel/sky130/versions/8afc8346a57fe1ab7934ba5a6056ea8b43078e71 \
        ghcr.io/librelane/librelane:3.0.17 bash -c "tr -d '\r' < /s/fmax.sh > /tmp/f.sh && tr -d '\r' < /s/fmax_sta.tcl > /tmp/f.tcl && bash /tmp/f.sh"
fi

run1() { CORNER=$1 PERIOD=$2 sta -no_splash -exit /tmp/f.tcl 2>&1 | grep -E "^(RESULT|R2RPATH|CHECKS)|Error"; }
get()  { echo "$1" | grep -o "$2=[^ ]*" | head -1 | cut -d= -f2; }
P0=$(grep -oE 'create_clock .*-period [0-9.]+' $RUN/final/sdc/tt_um_hust_apb_uart.sdc | grep -oE '[0-9.]+$')
echo "# chu kỳ signoff $P0 ns; Pmin làm tròn lên 0.01 ns"
printf "%-18s %-4s %8s %10s %14s %16s %8s\n" corner path Pmin_ns Fmax_MHz slack@Pmin slack@Pmin-0.01 mpw
for c in nom_tt_025C_1v80 nom_ss_100C_1v60 nom_ff_n40C_1v95 min_tt_025C_1v80 min_ss_100C_1v60 min_ff_n40C_1v95 \
         max_tt_025C_1v80 max_ss_100C_1v60 max_ff_n40C_1v95; do
    base=$(run1 $c $P0)
    echo "# ${base//$'\n'/$'\n'# }"          # image không có sed
    for k in r2r all; do
        s=$(get "$base" $k)
        p=$(python3 -c "import math; print(f'{math.ceil(($P0 - ($s)) * 100 - 1e-6) / 100:.2f}')")
        pm=$(python3 -c "print(f'{$p - 0.01:.2f}')")
        a=$(run1 $c $p); b=$(run1 $c $pm)
        printf "%-18s %-4s %8s %10s %14s %16s %8s\n" $c $k $p $(python3 -c "print(f'{1000/$p:.1f}')") \
            $(get "$a" $k) $(get "$b" $k) $(get "$a" mpw_viol)
    done
done
