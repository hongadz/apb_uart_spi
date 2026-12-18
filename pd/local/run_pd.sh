#!/bin/bash
# Harden tt_um_hust_apb_uart bằng LibreLane 3.0.17 trong Docker (giống ./tt/tt_tool.py --harden),
# rồi chạy test cocotb của TT trên RTL và netlist sau P&R. Chạy trong Git Bash ở gốc repo:
#   bash pd/local/run_pd.sh [REF=HEAD] [OUT=pd/local/out]
# Cần: Docker Desktop, volume PDK "ttpdk" (xem pd/local/README.md), thư mục pd/local/wheels (cocotb).
set -eu
export MSYS_NO_PATHCONV=1
REF=${REF:-HEAD}
ROOT=$(git rev-parse --show-toplevel)
OUT=${OUT:-$ROOT/pd/local/out}
IMG=ghcr.io/librelane/librelane:3.0.17
P="$OUT/proj"
rm -rf "$OUT" && mkdir -p "$P/src" "$P/test"
# 1. dự án TT từ REF: src/ = rtl/*.v (thêm `default_nettype none), config.json, info.yaml, test/
for f in $(git -C "$ROOT" ls-tree --name-only "$REF" rtl/ | grep '\.v$'); do
    { echo '`default_nettype none'; git -C "$ROOT" show "$REF:$f"; } > "$P/src/$(basename "$f")"
done
git -C "$ROOT" show "$REF:pd/config/config.json" > "$P/src/config.json"
git -C "$ROOT" show "$REF:pd/config/info.yaml"   > "$P/info.yaml"
for f in $(git -C "$ROOT" ls-tree --name-only "$REF" pd/config/ | grep '\.cells$'); do   # danh sách cell (dir::*.cells)
    git -C "$ROOT" show "$REF:$f" > "$P/src/$(basename "$f")"
done
for f in tb.v test.py; do git -C "$ROOT" show "$REF:pd/test/$f" > "$P/test/$f"; done
git clone -q --depth 1 https://github.com/TinyTapeout/tt-support-tools.git "$P/tt"
cp "$ROOT/pd/local/"*.py "$P/"
# 2. user_config.json + config_merged.json (như tt_tool --create-user-config)
docker run --rm -v "$P:/p" $IMG python3 /p/gen_cfg.py /p > /dev/null
# 3. harden (chạy trong ổ của container cho nhanh, rồi chép kết quả ra)
docker run --rm -v "$P:/p" -v ttpdk:/pdk $IMG bash -c '
  rm -rf /work && cp -r /p /work && cd /work && mkdir -p runs/wokwi &&
  python3 -m librelane --pdk-root /pdk --pdk sky130A --run-tag wokwi --force-run-dir runs/wokwi src/config_merged.json > /p/harden.log 2>&1;
  rc=$?; cp -r runs /p/; echo "librelane rc=$rc"; exit $rc'
# 4. ảnh layout
cp "$P/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds" "$P/gds.gds"
docker run --rm -v "$P:/p" -v ttpdk:/pdk -e QT_QPA_PLATFORM=offscreen $IMG klayout -zz -r /p/render.py > /dev/null
# 5. test cocotb của TT: RTL và netlist sau P&R (pnl)
cp "$P/runs/wokwi/final/pnl/tt_um_hust_apb_uart.pnl.v" "$P/test/gate_level_netlist.v"
docker run --rm -v "$P:/p" -v ttpdk:/pdk -v "$ROOT/pd/local/wheels:/wheels" -e PDK_ROOT=/pdk $IMG bash -c '
  python3 -m venv --system-site-packages /tmp/v > /dev/null && . /tmp/v/bin/activate &&
  pip install -q --no-index --find-links /wheels cocotb==2.1.0 pytest==8.4.2 &&
  for m in rtl gl; do python3 /p/run_cocotb.py $m /p/src /p/test > /p/cocotb_$m.log 2>&1; echo "== $m"; grep -E "TESTS=" /p/cocotb_$m.log; done'
echo "Kết quả: $P/runs/wokwi/final (metrics.csv, gds, nl, pnl, ...), $P/layout.png"
