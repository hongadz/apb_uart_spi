#!/bin/bash
# So sánh từng chu kỳ RTL hiện tại (rtl/) với RTL ở một commit tham chiếu.
#   bash dv/lockstep/run_lockstep.sh [REF=main] [CYCLES=2000000] [SEEDS="1 2 3 7 42 2026"]
# Cần Questa (vlib/vlog/vsim) trong PATH và chạy trong repo git.
# RTL tham chiếu lấy bằng git show <REF>:rtl/*.v, mọi tên module được thêm đuôi _ref.
# Kết quả: dòng SUMMARY và LOCKSTEP_PASS/FAIL của từng (testbench, seed); mã thoát 0 khi mọi lần PASS.
set -u
REF=${REF:-main}
CYCLES=${CYCLES:-2000000}
SEEDS=${SEEDS:-"1 2 3 7 42 2026"}
ROOT=$(git rev-parse --show-toplevel) || exit 2
HERE="$ROOT/dv/lockstep"
OUT="$HERE/out"
rm -rf "$OUT" && mkdir -p "$OUT/rtl_ref" || exit 2

for f in $(git -C "$ROOT" ls-tree --name-only "$REF" rtl/ | grep '\.v$'); do
    git -C "$ROOT" show "$REF:$f" > "$OUT/rtl_ref/$(basename "$f")" || exit 2
done
mods=$(grep -h -oE '^module +[A-Za-z0-9_]+' "$OUT"/rtl_ref/*.v | awk '{print $2}' | sort -u)
for f in "$OUT"/rtl_ref/*.v; do
    for m in $mods; do sed -i -E "s/\b$m\b/${m}_ref/g" "$f"; done
done

cd "$OUT" || exit 2
vlib work > /dev/null
vlog -sv -quiet +incdir+"$HERE" "$ROOT"/rtl/*.v rtl_ref/*.v "$HERE/tb_ls_core.sv" "$HERE/tb_ls_tt.sv" > vlog.log 2>&1 \
    || { cat vlog.log; exit 2; }

fail=0
for tb in tb_ls_core tb_ls_tt; do
    for s in $SEEDS; do
        vsim -c -quiet -sv_seed "$s" "$tb" +SEED="$s" +CYCLES="$CYCLES" -do "run -all; quit -f" > "sim_${tb}_${s}.log" 2>&1
        grep -E "SUMMARY|MISMATCH|X_OUT|\*\* (Error|Fatal)" "sim_${tb}_${s}.log" | sed 's/^# //'
        grep -q "LOCKSTEP_PASS" "sim_${tb}_${s}.log" || { echo "FAIL $tb seed=$s"; fail=1; }
    done
done
[ $fail -eq 0 ] && echo "LOCKSTEP REF=$REF: tất cả PASS" || echo "LOCKSTEP REF=$REF: có FAIL"
exit $fail
