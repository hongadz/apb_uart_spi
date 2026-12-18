# Một lần STA trên netlist sau P&R (SPEF + SDC signoff), chỉ đổi chu kỳ clock. Dùng bởi fmax.sh.
# env: CORNER (vd. max_ss_100C_1v60), PERIOD (ns), RUN (runs/wokwi), PDK (thư mục phiên bản PDK)
set corner $::env(CORNER)
set period $::env(PERIOD)
set run    $::env(RUN)
set pdk    $::env(PDK)

regexp {^(nom|min|max)_(.*)$} $corner -> rc pvt
read_liberty $pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__$pvt.lib
read_verilog $run/final/nl/tt_um_hust_apb_uart.nl.v
link_design tt_um_hust_apb_uart
read_spef $run/final/spef/$rc/tt_um_hust_apb_uart.$rc.spef

# SDC signoff, chỉ thay chu kỳ; delay vào/ra giữ nguyên giá trị tuyệt đối (ns)
set fh [open $run/final/sdc/tt_um_hust_apb_uart.sdc r]; set sdc [read $fh]; close $fh
regsub {create_clock -name clk -period [0-9.]+} $sdc "create_clock -name clk -period $period" sdc
set tmp /tmp/fmax_[pid].sdc
set fh [open $tmp w]; puts $fh $sdc; close $fh
read_sdc $tmp

proc worst {args} {
  set pe [lindex [eval find_timing_paths $args -group_path_count 1 -sort_by_slack] 0]
  if {$pe eq ""} { return [list NA - -] }
  return [list [format %.4f [expr {[$pe slack]*1e9}]] \
               [get_full_name [[$pe path] pin]] \
               [get_full_name [[[$pe path] start_path] pin]]]
}
set r2r  [worst -from [all_registers -clock_pins] -to [all_registers -data_pins] -path_delay max]
set all  [worst -path_delay max]
set hold [worst -path_delay min]
set in2r [worst -from [all_inputs] -to [all_registers -data_pins] -path_delay max]
set r2o  [worst -from [all_registers -clock_pins] -to [all_outputs] -path_delay max]
set i2o  [worst -from [all_inputs] -to [all_outputs] -path_delay max]

# min pulse width / min period của flip-flop và cây clock
with_output_to_variable chk { report_check_types -min_pulse_width -min_period -violators }
set mpw [expr {[string trim $chk] eq "" ? 0 : "YES"}]
if {$mpw ne 0} { puts "CHECKS corner=$corner period=$period\n$chk" }

puts "RESULT corner=$corner period=$period r2r=[lindex $r2r 0] all=[lindex $all 0] hold=[lindex $hold 0] in2reg=[lindex $in2r 0] reg2out=[lindex $r2o 0] in2out=[lindex $i2o 0] mpw_viol=$mpw"
puts "R2RPATH corner=$corner from=[lindex $r2r 2] to=[lindex $r2r 1]"
