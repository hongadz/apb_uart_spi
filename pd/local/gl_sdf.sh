#!/bin/bash
# Mô phỏng netlist sau P&R có timing (SDF) bằng Questa trên Windows, cho từng corner:
#   (1) suite spi của đội (25 test, seed 1), (2) lockstep netlist + SDF so với RTL tham chiếu.
#   bash pd/local/gl_sdf.sh <public-tests đã chép dv/ đè lên> [FINAL=pd/local/out/proj/runs/wokwi/final]
#        [CORNERS="max_ss_100C_1v60 nom_tt_025C_1v80 min_ff_n40C_1v95"] [REF=main] [CYCLES=1000000] [SEEDS="1 2"]
# Cần chạy pd/local/run_pd.sh trước (SDF không lưu trong pd/out).
#
# - Cell model sky130 không định nghĩa FUNCTIONAL (dùng khối specify), bỏ cell lpflow_bleeder_1 vì model của nó
#   lỗi khi không có chân nguồn (thiết kế không dùng cell này).
# - Tắt timing check ở 5 flip-flop tầng đầu của sync2 (u_sync_*.s1): chúng nhận chân vào bất đồng bộ nên vi phạm
#   setup/hold là đúng bản chất; mọi flip-flop khác vẫn được kiểm, có vi phạm là FAIL. +no_notifier: vi phạm chỉ báo,
#   không ép X.
# - Hai assertion cấp chân của tt_checker giả định đường tổ hợp cs_n → miso không có delay (ap_miso_idle lấy mẫu ở sườn
#   clock; ap_miso_idle_at_cs_rise cho 1 ns). Delay thật 0.5–1.3 ns tuỳ corner, nên khi cs_n lên sát sườn clock (master
#   SPI có pha ngẫu nhiên) chúng báo lỗi. Script tách riêng các lỗi chỉ gồm hai assertion này (cột MISO_DELAY).
set -u
export MSYS_NO_PATHCONV=1
PT=$(cd "$1" && pwd)
ROOT=$(git rev-parse --show-toplevel)
FINAL=${FINAL:-$ROOT/pd/local/out/proj/runs/wokwi/final}
CORNERS=${CORNERS:-"max_ss_100C_1v60 nom_tt_025C_1v80 min_ff_n40C_1v95"}
REF=${REF:-main}
CYCLES=${CYCLES:-1000000}
SEEDS=${SEEDS:-"1 2"}
NL="$FINAL/nl/tt_um_hust_apb_uart.nl.v"
CELLS="-suppress 2892 +define+SKY130_FD_SC_HD__LPFLOW_BLEEDER_1_V $ROOT/syn/lib/primitives.v $ROOT/syn/lib/sky130_fd_sc_hd.v"
SYNC=$(awk '/^ *sky130_fd_sc_hd__df[a-z]+_[0-9]+ /{inst=$2} /u_sync_[a-z]+\.s1 *\)/ && /\.Q\(/{print inst}' "$NL" | sort -u)
OUT="$ROOT/pd/local/out_sdf"; rm -rf "$OUT"; mkdir -p "$OUT/rtl_ref"; cd "$OUT"

# biên dịch một lần
vlib work > /dev/null
vlog -quiet $CELLS "$NL" > vlog.log 2>&1 && (cd "$PT" && vlog -sv -quiet -work "$OUT/work" -f files_spi.f) >> vlog.log 2>&1 || { tail vlog.log; exit 2; }
for f in $(git -C "$ROOT" ls-tree --name-only "$REF" rtl/ | grep '\.v$'); do git -C "$ROOT" show "$REF:$f" > rtl_ref/$(basename $f); done
mods=$(grep -h -oE '^module +[A-Za-z0-9_]+' rtl_ref/*.v | awk '{print $2}' | sort -u)
for f in rtl_ref/*.v; do for m in $mods; do sed -i -E "s/\b$m\b/${m}_ref/g" "$f"; done; done
vlib lsw > /dev/null
vlog -quiet -work lsw $CELLS "$NL" > vlog_ls.log 2>&1 && vlog -sv -quiet -work lsw +incdir+"$ROOT/dv/lockstep" rtl_ref/*.v "$ROOT/dv/lockstep/tb_ls_tt.sv" >> vlog_ls.log 2>&1 || { tail vlog_ls.log; exit 2; }
TV='\*\* Error: \$(setup|hold|recovery|removal|width|period)'

for c in $CORNERS; do
  SDF="$FINAL/sdf/$c/tt_um_hust_apb_uart__$c.sdf"
  TC=""; for i in $SYNC; do TC="$TC tcheck_set {/tb_tt_top/dut/$i} OFF;"; done
  pass=0; miso=0; fail=0
  for t in $(grep -vE '^\s*(#|$)' "$PT/suites/spi.txt" | awk '{print $1}'); do
    echo 2 > sim.status
    vsim -c -quiet -novopt -suppress 2685,2718,12110 +no_notifier -sdftyp /tb_tt_top/dut="$SDF" -lib work tb_tt_top +TEST=$t +SEED=1 \
         -do "$TC onfinish stop; run -all; quit -code [exec cat sim.status]" > spi_${c}_$t.log 2>&1
    tv=$(grep -cE "$TV" spi_${c}_$t.log)
    other=$(grep -E ' ERR ' spi_${c}_$t.log | grep -vcE 'SVA ap_miso_idle(_at_cs_rise)? vi phạm')
    if [ "$tv" = 0 ] && grep -qE "^# PASS $t( |$)" spi_${c}_$t.log; then pass=$((pass+1))
    elif [ "$tv" = 0 ] && [ "$other" = 0 ] && grep -q "SDF Backannotation Successfully Completed" spi_${c}_$t.log; then miso=$((miso+1))
    else fail=$((fail+1)); echo "[$c] FAIL $t (vi phạm timing=$tv, lỗi TB khác=$other, xem $OUT/spi_${c}_$t.log)"; fi
  done
  echo "[$c] spi: PASS=$pass MISO_DELAY=$miso FAIL=$fail"
  TL=""; for i in $SYNC; do TL="$TL tcheck_set {/tb_ls_tt/u_new/$i} OFF;"; done
  for s in $SEEDS; do
    vsim -c -quiet -novopt -suppress 12110 +no_notifier -sdftyp /tb_ls_tt/u_new="$SDF" -lib lsw -sv_seed $s tb_ls_tt +SEED=$s +CYCLES=$CYCLES \
         -do "$TL run -all; quit -f" > ls_${c}_$s.log 2>&1
    echo "[$c] lockstep seed=$s: $(grep -oE 'mismatches=[0-9]+ x_out=[0-9]+' ls_${c}_$s.log) vi phạm timing=$(grep -cE "$TV" ls_${c}_$s.log) $(grep -oE 'LOCKSTEP_(PASS|FAIL)' ls_${c}_$s.log)"
  done
done
