#!/bin/bash
# syn/run.sh: tổng hợp Yosys + phân tích STA cho apb_uart.
# Chạy từ thư mục gốc của dự án: ~/Workspace/UART_FINAL/abp_uart_spi
set -e

mkdir -p syn/out

echo "[1/3] Bắt đầu tổng hợp bằng Yosys..."
yosys -q -l syn/out/yosys.log -s syn/synth.ys

echo "[2/3] Kiểm tra Latch..."
# synth.ys đã dừng nếu có latch (select -assert-none); kiểm tra thêm trên netlist
if grep -qE "sky130_fd_sc_hd__(dlx|dlr|dlcl)" syn/out/apb_uart_syn.v; then
    echo "LỖI: netlist có cell latch!"
    exit 1
fi
echo "=> Netlist sạch latch."

echo "[3/3] Bắt đầu phân tích timing bằng OpenSTA..."
sta -exit syn/sta.tcl | tee syn/out/sta.log

echo "Hoàn thành! Xem kết quả chi tiết trong thư mục syn/out/"
