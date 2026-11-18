`default_nettype none

// -----------------------------------------------------------------------------
// Bộ phát UART = uart_tx_ctrl (FSM) + uart_tx_dp (datapath)
// -----------------------------------------------------------------------------
module uart_tx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       srst,
    input  wire       tick,
    input  wire       start,        // xung 1 chu kỳ, chỉ đến khi tx_done = 1
    input  wire       cts_s,        // cts_n đã đồng bộ
    input  wire [7:0] data,
    input  wire [1:0] data_bits,    // 00:5 … 11:8
    input  wire       stop_bits,    // 0:1 stop, 1:2 stop
    input  wire       parity_en,
    input  wire       parity_type,  // 1: chẵn, 0: lẻ
    output wire       tx,
    output wire       tx_done
);
    wire bit_end, last_bit;
    wire dp_srst, dp_load, dp_start, dp_first, dp_next, dp_par, dp_stop, dp_done;

    uart_tx_ctrl u_ctrl (
        .clk(clk), .rst_n(rst_n), .srst(srst),
        .start(start), .tick(tick), .cts_s(cts_s),
        .bit_end(bit_end), .last_bit(last_bit),
        .parity_en(parity_en), .stop_bits(stop_bits),
        .dp_srst(dp_srst), .dp_load(dp_load), .dp_start(dp_start), .dp_first(dp_first),
        .dp_next(dp_next), .dp_par(dp_par), .dp_stop(dp_stop), .dp_done(dp_done)
    );

    uart_tx_dp u_dp (
        .clk(clk), .rst_n(rst_n), .tick(tick),
        .data(data), .data_bits(data_bits), .parity_type(parity_type),
        .dp_srst(dp_srst), .dp_load(dp_load), .dp_start(dp_start), .dp_first(dp_first),
        .dp_next(dp_next), .dp_par(dp_par), .dp_stop(dp_stop), .dp_done(dp_done),
        .tx(tx), .tx_done(tx_done),
        .bit_end(bit_end), .last_bit(last_bit)
    );
endmodule

`default_nettype wire
