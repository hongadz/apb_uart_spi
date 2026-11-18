`default_nettype none

// -----------------------------------------------------------------------------
// Bộ thu UART
//   IDLE: nhìn rx tại mỗi tick; thấy 0 sau khi đã thấy 1 → START (tick_cnt = 0).
//   Lấy mẫu khi tick_cnt chuyển 7→8 (tick 8 = giữa bit), sang bit khi 15→0.
//   Lấy mẫu stop bit cuối xong → rx_valid, về IDLE ngay (bỏ nửa sau stop cuối).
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
    output reg  [7:0] data,         // rx_data[7:N] = 0
    output reg        rx_valid,     // xung 1 chu kỳ khi khung xong
    output reg        perr,         // có hiệu lực khi rx_valid = 1
    output reg        ferr,
    output reg        busy
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_START = 3'd1,
                     S_DATA  = 3'd2,
                     S_PAR   = 3'd3,
                     S_STOP  = 3'd4;

    reg [2:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_cnt;
    reg       stop_cnt;
    reg       par_acc;
    reg       armed;        // đã thấy rx = 1 ở IDLE (chống bắt lại khi đường dây giữ 0)

    wire [2:0] last_bit = {1'b0, data_bits} + 3'd4;
    wire       samp     = tick && (tick_cnt == 4'd7);
    wire       bit_end  = tick && (tick_cnt == 4'd15);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            par_acc  <= 1'b0;
            armed    <= 1'b0;
            data     <= 8'd0;
            rx_valid <= 1'b0;
            perr     <= 1'b0;
            ferr     <= 1'b0;
            busy     <= 1'b0;
        end else if (srst || !rx_en) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            par_acc  <= 1'b0;
            armed    <= 1'b0;
            rx_valid <= 1'b0;
            busy     <= 1'b0;
            if (srst) begin
                data <= 8'd0;
                perr <= 1'b0;
                ferr <= 1'b0;
            end
        end else begin
            rx_valid <= 1'b0;
            if (tick) tick_cnt <= tick_cnt + 4'd1;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (tick) begin
                        if (rx_s) begin
                            armed <= 1'b1;
                        end else if (armed) begin
                            tick_cnt <= 4'd0;
                            state    <= S_START;
                        end
                    end
                end
                S_START: begin
                    if (samp) begin
                        if (rx_s) begin
                            state <= S_IDLE;            // start giả (xung ngắn)
                        end else begin
                            busy    <= 1'b1;            // start hợp lệ
                            data    <= 8'd0;
                            par_acc <= 1'b0;
                            perr    <= 1'b0;
                            ferr    <= 1'b0;
                        end
                    end
                    if (bit_end) begin
                        bit_cnt <= 3'd0;
                        state   <= S_DATA;
                    end
                end
                S_DATA: begin
                    if (samp) begin
                        data[bit_cnt] <= rx_s;
                        par_acc       <= par_acc ^ rx_s;
                    end
                    if (bit_end) begin
                        if (bit_cnt == last_bit) begin
                            stop_cnt <= 1'b0;
                            state    <= parity_en ? S_PAR : S_STOP;
                        end else begin
                            bit_cnt <= bit_cnt + 3'd1;
                        end
                    end
                end
                S_PAR: begin
                    // chẵn: XOR(dữ liệu, parity) phải = 0; lẻ: phải = 1
                    if (samp) perr <= par_acc ^ rx_s ^ ~parity_type;
                    if (bit_end) begin
                        stop_cnt <= 1'b0;
                        state    <= S_STOP;
                    end
                end
                S_STOP: begin
                    if (samp) begin
                        if (!rx_s) ferr <= 1'b1;
                        if (stop_cnt == stop_bits) begin
                            rx_valid <= 1'b1;
                            busy     <= 1'b0;
                            armed    <= rx_s;
                            state    <= S_IDLE;
                        end
                    end
                    if (bit_end) stop_cnt <= 1'b1;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
