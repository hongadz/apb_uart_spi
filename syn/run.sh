#!/bin/bash
# syn/run.sh: tổng hợp + STA cho apb_uart. Chạy từ thư mục UART_FINAL.
set -e
mkdir -p syn/out
yosys -q -l syn/out/yosys.log -s syn/synth.ys
grep -qi "latch inferred" syn/out/yosys.log && { echo "CÓ LATCH!"; exit 1; } || true
sta -exit syn/sta.tcl | tee syn/out/sta.log
