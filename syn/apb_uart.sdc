# ===================== Clock =====================
# Một miền clock pclk, 25 MHz -> chu kỳ 40 ns (đặc tả §1)
create_clock -name pclk -period 40.0 [get_ports pclk]
# Dự phòng jitter + skew vì chưa có cây clock thật
set_clock_uncertainty 0.5 [get_clocks pclk]
set_clock_transition  0.15 [get_clocks pclk]

# ===================== Input APB =====================
# Giả định master APB dùng ~20 % chu kỳ: tín hiệu đến chân 8 ns sau cạnh clock
set_input_delay  8.0 -clock pclk [get_ports {psel penable pwrite paddr[*] pstrb[*] pwdata[*]}]

# ===================== Output =====================
# Mạch nhận bên ngoài cần dữ liệu sẵn sàng 8 ns trước cạnh clock kế tiếp
set_output_delay 8.0 -clock pclk [get_ports {pready pslverr prdata[*] tx rts_n irq}]

# ===================== Reset =====================
# presetn bất đồng bộ khi assert, nhưng khi NHẢ reset vẫn phải thoả recovery/removal
set_input_delay  8.0 -clock pclk [get_ports presetn]

# ===================== Tín hiệu bất đồng bộ =====================
# rx, cts_n đến bất kỳ lúc nào, đã qua sync2 (2 FF) -> không có ý nghĩa timing
set_false_path -from [get_ports {rx cts_n}]

# ===================== Môi trường điện =====================
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y [all_inputs]
set_load 0.05 [all_outputs]          ;# pF
