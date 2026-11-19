`default_nettype none

// -----------------------------------------------------------------------------
// Bộ thu UART = uart_rx_ctrl (FSM) + uart_rx_dp (datapath)
//   Lấy mẫu ở giữa mỗi bit (tick 8); kiểm tra mọi stop bit; về IDLE ngay sau
//   khi lấy mẫu stop bit cuối.
// -----------------------------------------------------------------------------
module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       srst,
    input  wire       tick,
    input  wire       rx_s,         // rx đã đồng bộ
    input  wire       rx_en,        // = ~rx_dis
    input  wire [1:0] data_bits,
    input  wire       stop_bits,
    input  wire       parity_en,
    input  wire       parity_type,
    output wire [7:0] data,         // rx_data[7:N] = 0
    output wire       rx_valid,     // xung 1 chu kỳ khi khung xong
    output wire       perr,         // có hiệu lực khi rx_valid = 1
    output wire       ferr,
    output wire       busy
);
    wire armed, samp, bit_end, last_bit;
    wire dp_srst, dp_abort, dp_arm, dp_cnt_clr, dp_accept, dp_bit_clr;
    wire dp_sample_data, dp_next_bit, dp_sample_par, dp_sample_stop, dp_done;

    uart_rx_ctrl u_ctrl (
        .clk(clk), .rst_n(rst_n), .srst(srst), .rx_en(rx_en),
        .tick(tick), .rx_s(rx_s), .armed(armed),
        .samp(samp), .bit_end(bit_end), .last_bit(last_bit),
        .parity_en(parity_en), .stop_bits(stop_bits),
        .dp_srst(dp_srst), .dp_abort(dp_abort), .dp_arm(dp_arm), .dp_cnt_clr(dp_cnt_clr),
        .dp_accept(dp_accept), .dp_bit_clr(dp_bit_clr), .dp_sample_data(dp_sample_data),
        .dp_next_bit(dp_next_bit), .dp_sample_par(dp_sample_par),
        .dp_sample_stop(dp_sample_stop), .dp_done(dp_done)
    );

    uart_rx_dp u_dp (
        .clk(clk), .rst_n(rst_n), .tick(tick), .rx_s(rx_s),
        .data_bits(data_bits), .parity_type(parity_type),
        .dp_srst(dp_srst), .dp_abort(dp_abort), .dp_arm(dp_arm), .dp_cnt_clr(dp_cnt_clr),
        .dp_accept(dp_accept), .dp_bit_clr(dp_bit_clr), .dp_sample_data(dp_sample_data),
        .dp_next_bit(dp_next_bit), .dp_sample_par(dp_sample_par),
        .dp_sample_stop(dp_sample_stop), .dp_done(dp_done),
        .data(data), .rx_valid(rx_valid), .perr(perr), .ferr(ferr), .busy(busy),
        .armed(armed), .samp(samp), .bit_end(bit_end), .last_bit(last_bit)
    );
endmodule

`default_nettype wire
