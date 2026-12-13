// tt_if — chân của wrapper tt_um_hust_apb_uart (spec mục 2, bảng chân Tiny Tapeout; mục 11 khung SPI):
// rst_n, ba chân SPI vào (do SpiMaster lái), chân dự phòng ui_in[7:5], và mọi chân ra uo_out, uio_out, uio_oe.
// rx, cts_n, tx, rts_n, irq đi qua uart_if của khung để tái dùng UartExtTx, UartExtRx.
`timescale 1ns/1ps
interface tt_if (input logic clk);
  logic       rst_n = 1'b0;   // nối rst_n của wrapper (presetn)
  logic       cs_n  = 1'b1;   // ui_in[2]
  logic       sclk  = 1'b0;   // ui_in[3], mode 0: nghỉ ở 0
  logic       mosi  = 1'b0;   // ui_in[4]
  logic [2:0] spare = 3'b000; // ui_in[7:5] dự phòng (scan_en, scan_in, test_mode), đội không làm DFT: giữ 0
  logic [7:0] uo_out;
  logic [7:0] uio_out;
  logic [7:0] uio_oe;

  // uo_out: [0] tx, [1] rts_n, [2] spi_miso, [3] tx_done, [4] rx_done, [5] parity_err, [6] irq, [7] dự phòng
  wire miso       = uo_out[2];
  wire tx_done    = uo_out[3];
  wire rx_done    = uo_out[4];
  wire parity_err = uo_out[5];
  wire irq        = uo_out[6];
endinterface
