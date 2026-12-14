# Chạy test cocotb của pd/test giống Makefile (RTL hoặc GATES=yes) bằng cocotb_tools.runner + icarus
import os, sys
from cocotb_tools.runner import get_runner
mode, src, test = sys.argv[1], sys.argv[2], sys.argv[3]
srcs = "sync2.v uart_baud_gen.v uart_tx_ctrl.v uart_tx_dp.v uart_tx.v uart_rx_ctrl.v uart_rx_dp.v uart_rx.v apb_slave.v uart_regs.v apb_uart_core.v spi2apb_ctrl.v spi2apb_dp.v spi2apb.v tt_um_hust_apb_uart.v".split()
defines = {}
if mode == "rtl":
    files = [f"{src}/{f}" for f in srcs]
else:
    pdk = os.environ["PDK_ROOT"] + "/sky130A/libs.ref/sky130_fd_sc_hd/verilog"
    files = [f"{pdk}/primitives.v", f"{pdk}/sky130_fd_sc_hd.v", f"{test}/gate_level_netlist.v"]
    defines = {"GL_TEST": 1, "FUNCTIONAL": 1, "USE_POWER_PINS": 1, "SIM": 1, "UNIT_DELAY": "#1"}
files.append(f"{test}/tb.v")
r = get_runner("icarus")
r.build(sources=files, hdl_toplevel="tb", includes=[src], defines=defines,
        build_dir=f"{test}/sim_build/{mode}", always=True, timescale=("1ns", "1ps"))
res = r.test(hdl_toplevel="tb", test_module="test", build_dir=f"{test}/sim_build/{mode}",
             test_dir=test, results_xml=f"{test}/results_{mode}.xml")
print("RESULTS_XML", res)
