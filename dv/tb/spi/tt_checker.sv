// tt_checker — module tb_tt_checker: assertion cấp chân của wrapper tt_um_hust_apb_uart (spec mục 2, 11).
// Vi phạm được đếm vào tb_pkg::n_errors qua sva_fail(), như tb_checker của khung.
`timescale 1ns/1ps
`default_nettype none
module tb_tt_checker (
  input wire logic       clk,
  input wire logic       rst_n,
  input wire logic       cs_n,
  input wire logic       sclk,
  input wire logic [7:0] uo_out,
  input wire logic [7:0] uio_oe
);
  import tb_pkg::*;

  wire miso = uo_out[2];

  // MISO = 0 khi spi_cs_n = 1 (spec 11), kể cả trong reset; kiểm ở mọi sườn pclk
  ap_miso_idle: assert property (@(posedge clk) cs_n |-> (miso === 1'b0))
    else sva_fail("ap_miso_idle");

  // ... và ngay sau sườn lên của cs_n (che bằng chân cs_n, không chờ bộ đồng bộ): kiểm 1 ns sau sườn lên
  always @(posedge cs_n) begin
    #1;
    if (cs_n === 1'b1 && miso !== 1'b0) sva_fail("ap_miso_idle_at_cs_rise");
  end

  // Mode 0: slave đổi MISO ở sườn xuống SCLK, MISO giữ ổn định trong nửa chu kỳ SCLK cao
  always @(miso) begin
    if (cs_n === 1'b0 && sclk === 1'b1) sva_fail("ap_miso_stable_sclk_high");
  end

  // uio không dùng: uio_oe = 0 (spec 2)
  ap_uio_oe_zero: assert property (@(posedge clk) uio_oe === 8'h00)
    else sva_fail("ap_uio_oe_zero");

  // Sau reset mọi chân ra đã xác định; uo_out[7] (dự phòng) là hằng (đội không làm DFT nối chân dự phòng về hằng)
  ap_uo_known: assert property (@(posedge clk) disable iff (!rst_n) !$isunknown(uo_out))
    else sva_fail("ap_uo_known");

  ap_uo7_const: assert property (@(posedge clk) disable iff (!rst_n) $stable(uo_out[7]))
    else sva_fail("ap_uo7_const");

  // Sau reset: tx = 1, rts_n = 1, irq = 0 (spec 2), quan sát trên chân wrapper
  ap_reset_pins: assert property (@(posedge clk) $rose(rst_n) |-> (uo_out[0] && uo_out[1] && !uo_out[6]))
    else sva_fail("ap_reset_pins");

endmodule
`default_nettype wire
