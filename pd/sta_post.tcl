# STA sau layout, corner ss + ký sinh max
read_liberty syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
read_verilog pd/out/nl/tt_um_hust_apb_uart.nl.v
link_design  tt_um_hust_apb_uart
read_spef    pd/out/spef/max/tt_um_hust_apb_uart.max.spef
read_sdc     pd/out/sdc/tt_um_hust_apb_uart.sdc

report_worst_slack -max
report_worst_slack -min
report_tns
report_clock_skew
report_check_types -max_slew -max_capacitance -violators
