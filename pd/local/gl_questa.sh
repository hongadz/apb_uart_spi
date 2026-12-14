#!/bin/bash
# Mô phỏng netlist sau P&R bằng Questa trên Windows:
#   (1) suite spi của đội (25 test × 3 seed), (2) lockstep netlist so với RTL tham chiếu.
#   bash pd/local/gl_questa.sh <public-tests đã chép dv/ đè lên> [NL=pd/out/nl/tt_um_hust_apb_uart.nl.v] [REF=main]
# Cell model: CELLS=<thư mục có primitives.v, sky130_fd_sc_hd.v> (mặc định syn/lib).
set -u
PT=$(cd "$1" && pwd)
ROOT=$(git rev-parse --show-toplevel)
NL=${NL:-$ROOT/pd/out/nl/tt_um_hust_apb_uart.nl.v}
NL="$(cd "$(dirname "$NL")" && pwd)/$(basename "$NL")"
REF=${REF:-main}
CELLS=${CELLS:-$ROOT/syn/lib}
OUT="$ROOT/pd/local/out_gl"; rm -rf "$OUT"; mkdir -p "$OUT/rtl_ref"
cd "$OUT"
CELL_ARGS="-suppress 2892 +define+FUNCTIONAL +define+UNIT_DELAY=#1 $CELLS/primitives.v $CELLS/sky130_fd_sc_hd.v"
vlib work > /dev/null
vlog -quiet $CELL_ARGS > vlog.log 2>&1 && vlog -quiet -suppress 2892 "$NL" >> vlog.log 2>&1 \
  && (cd "$PT" && vlog -sv -quiet -work "$OUT/work" -f files_spi.f) >> vlog.log 2>&1 || { tail vlog.log; exit 2; }
pass=0; fail=0
for s in 1 7 2026; do
  for t in $(grep -vE '^\s*(#|$)' "$PT/suites/spi.txt" | awk '{print $1}'); do
    echo 2 > sim.status
    vsim -c -quiet -novopt -suppress 2685,2718,12110 -lib work tb_tt_top +TEST=$t +SEED=$s \
         -do "onfinish stop; run -all; quit -code [exec cat sim.status]" > sim_${t}_$s.log 2>&1
    if grep -qE "^# PASS $t( |$)" sim_${t}_$s.log && ! grep -qE "^# (\*\* (Error|Fatal)|FAIL)" sim_${t}_$s.log
    then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $t seed=$s (xem $OUT/sim_${t}_$s.log)"; fi
  done
done
echo "GL spi: PASS=$pass FAIL=$fail"
for f in $(git -C "$ROOT" ls-tree --name-only "$REF" rtl/ | grep '\.v$'); do git -C "$ROOT" show "$REF:$f" > rtl_ref/$(basename $f); done
mods=$(grep -h -oE '^module +[A-Za-z0-9_]+' rtl_ref/*.v | awk '{print $2}' | sort -u)
for f in rtl_ref/*.v; do for m in $mods; do sed -i -E "s/\b$m\b/${m}_ref/g" "$f"; done; done
vlib lsw > /dev/null
vlog -quiet -work lsw $CELL_ARGS "$NL" > vlog_ls.log 2>&1 && vlog -sv -quiet -work lsw +incdir+"$ROOT/dv/lockstep" rtl_ref/*.v "$ROOT/dv/lockstep/tb_ls_tt.sv" >> vlog_ls.log 2>&1 || { tail vlog_ls.log; exit 2; }
for s in 1 2 3; do
  vsim -c -quiet -lib lsw -sv_seed $s tb_ls_tt +SEED=$s +CYCLES=1000000 -do "run -all; quit -f" 2>&1 | grep -E "SUMMARY|LOCKSTEP_|MISMATCH|X_OUT" | sed 's/^# //'
done
