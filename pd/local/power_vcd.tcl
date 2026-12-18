# Công suất sau P&R với hoạt động lấy từ VCD của mô phỏng netlist + SDF (pd/local/meas.sh). env: CORNER, RUN, PDK, VCD
set corner $::env(CORNER); set run $::env(RUN); set pdk $::env(PDK)
regexp {^(nom|min|max)_(.*)$} $corner -> rc pvt
read_liberty $pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__$pvt.lib
read_verilog $run/final/nl/tt_um_hust_apb_uart.nl.v
link_design tt_um_hust_apb_uart
read_spef $run/final/spef/$rc/tt_um_hust_apb_uart.$rc.spef
read_sdc $run/final/sdc/tt_um_hust_apb_uart.sdc
if {[info exists ::env(VCD)]} {
  read_vcd -scope tb_tt_top/dut $::env(VCD)
  report_activity_annotation          ;# số pin có hoạt động từ VCD / chưa gán
}
puts "== POWER corner=$corner vcd=[expr {[info exists ::env(VCD)] ? $::env(VCD) : {default activity}}]"
report_power -digits 6
