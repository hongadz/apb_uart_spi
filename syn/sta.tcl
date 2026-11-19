set LIB  syn/lib/sky130_fd_sc_hd__ss_100C_1v60.lib
set NET  syn/out/apb_uart_syn.v
set SDC  syn/apb_uart.sdc
set OUT  syn/out

read_liberty $LIB
read_verilog $NET
link_design  apb_uart
read_sdc     $SDC

check_setup -verbose                                              > $OUT/check_setup.rpt
report_checks -path_delay max -group_path_count 10 -digits 3 \
              -fields {slew cap input_pins}                       > $OUT/setup_ss.rpt
report_checks -path_delay min -group_path_count 10 -digits 3 \
              -fields {slew cap input_pins}                       > $OUT/hold_ss.rpt
report_check_types -max_slew -max_capacitance -max_fanout -violators > $OUT/drv_ss.rpt

puts "==== corner ss_100C_1v60 ===="
report_worst_slack -max
report_worst_slack -min
report_tns
