`default_nettype none

// -----------------------------------------------------------------------------
// Bộ phát UART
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
    output reg        tx,
    output reg        tx_done
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_WAIT  = 3'd1,
                     S_START = 3'd2,
                     S_DATA  = 3'd3,
                     S_PAR   = 3'd4,
                     S_STOP  = 3'd5;

    reg [2:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_cnt;
    reg       stop_cnt;
    reg [7:0] shreg;
    reg       par;          // XOR các bit dữ liệu

    reg [7:0] mask;
    always @(*) begin
        case (data_bits)
            2'b00:   mask = 8'h1F;
            2'b01:   mask = 8'h3F;
            2'b10:   mask = 8'h7F;
            default: mask = 8'hFF;
        endcase
    end
    wire [7:0] dm       = data & mask;
    wire [2:0] last_bit = {1'b0, data_bits} + 3'd4;   // N - 1
    wire       bit_end  = tick && (tick_cnt == 4'd15);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            shreg    <= 8'd0;
            par      <= 1'b0;
            tx       <= 1'b1;
            tx_done  <= 1'b1;
        end else if (srst) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            shreg    <= 8'd0;
            par      <= 1'b0;
            tx       <= 1'b1;
            tx_done  <= 1'b1;
        end else begin
            if (tick) tick_cnt <= tick_cnt + 4'd1;
            case (state)
                S_IDLE: begin
                    tx <= 1'b1;
                    if (start) begin
                        shreg   <= dm;
                        par     <= ^dm;
                        tx_done <= 1'b0;
                        state   <= S_WAIT;
                    end
                end
                S_WAIT: begin
                    // cts_n chỉ xét trước start bit
                    if (tick && !cts_s) begin
                        tx       <= 1'b0;
                        tick_cnt <= 4'd0;
                        state    <= S_START;
                    end
                end
                S_START: begin
                    if (bit_end) begin
                        tx      <= shreg[0];
                        bit_cnt <= 3'd0;
                        state   <= S_DATA;
                    end
                end
                S_DATA: begin
                    if (bit_end) begin
                        if (bit_cnt == last_bit) begin
                            if (parity_en) begin
                                tx    <= par ^ ~parity_type;
                                state <= S_PAR;
                            end else begin
                                tx       <= 1'b1;
                                stop_cnt <= 1'b0;
                                state    <= S_STOP;
                            end
                        end else begin
                            tx      <= shreg[1];
                            shreg   <= {1'b0, shreg[7:1]};
                            bit_cnt <= bit_cnt + 3'd1;
                        end
                    end
                end
                S_PAR: begin
                    if (bit_end) begin
                        tx       <= 1'b1;
                        stop_cnt <= 1'b0;
                        state    <= S_STOP;
                    end
                end
                S_STOP: begin
                    if (bit_end) begin
                        if (stop_cnt == stop_bits) begin
                            tx_done <= 1'b1;
                            state   <= S_IDLE;
                        end else begin
                            stop_cnt <= 1'b1;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
