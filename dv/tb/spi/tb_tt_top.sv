// tb_tt_top — clock 25 MHz (chu kỳ 40 ns), DUT là wrapper tt_um_hust_apb_uart nối theo bảng chân Tiny Tapeout (spec mục 2):
// ui_in[0] rx, [1] cts_n, [2] spi_cs_n, [3] spi_sclk, [4] spi_mosi, [7:5] dự phòng; uo_out[0] tx, [1] rts_n, [2] spi_miso,
// [3] tx_done, [4] rx_done, [5] parity_err, [6] irq. Testbench chỉ chạm chân của wrapper (hộp đen), gọi tests_spi_pkg::run().
`timescale 1ns/1ps
`default_nettype none
module tb_tt_top;

  logic clk = 1'b0;
  always #(tb_pkg::T_PCLK_NS / 2.0) clk = ~clk;

  tt_if   tt   (.clk(clk));
  uart_if uart ();

  wire [7:0] ui_in = {tt.spare, tt.mosi, tt.sclk, tt.cs_n, uart.cts_n, uart.rx};
  wire [7:0] uo_out, uio_out, uio_oe;

  tt_um_hust_apb_uart dut (
    .ui_in   (ui_in),
    .uo_out  (uo_out),
    .uio_in  (8'h00),
    .uio_out (uio_out),
    .uio_oe  (uio_oe),
    .ena     (1'b1),
    .clk     (clk),
    .rst_n   (tt.rst_n)
  );

  assign tt.uo_out  = uo_out;
  assign tt.uio_out = uio_out;
  assign tt.uio_oe  = uio_oe;
  assign uart.tx    = uo_out[0];
  assign uart.rts_n = uo_out[1];
  assign uart.irq   = uo_out[6];

  tb_tt_checker chk (
    .clk    (clk),
    .rst_n  (tt.rst_n),
    .cs_n   (tt.cs_n),
    .sclk   (tt.sclk),
    .uo_out (uo_out),
    .uio_oe (uio_oe)
  );

  initial tests_spi_pkg::run(tt, uart);

  // VCD của DUT (net cấp netlist và chân của từng cell) trong cửa sổ đo công suất: +VCD=<file>
  initial begin
    string f;
    if ($value$plusargs("VCD=%s", f)) begin
      wait (tests_spi_pkg::g_vcd_on === 1'b1);
      $dumpfile(f);
      $dumpvars(2, dut);
    end
  end

endmodule
`default_nettype wire
