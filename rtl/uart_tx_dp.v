`default_nettype none

// -----------------------------------------------------------------------------
// uart_tx_dp — datapath của bộ phát (FSMD)
//   tick_cnt: đếm 16 tick mỗi bit (chạy tự do, xoá khi bắt đầu start bit)
//   bit_cnt : chỉ số bit dữ liệu
//   shreg   : thanh ghi dịch dữ liệu (đã che theo data_bits)
//   par     : XOR các bit dữ liệu
//   tx, tx_done: thanh ghi ra pad
// -----------------------------------------------------------------------------
module uart_tx_dp (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick,
    input  wire [7:0] data,
    input  wire [1:0] data_bits,    // 00:5 … 11:8
    input  wire       parity_type,  // 1: chẵn, 0: lẻ
    input  wire       dp_srst,
    input  wire       dp_load,
    input  wire       dp_start,
    input  wire       dp_first,
    input  wire       dp_next,
    input  wire       dp_par,
    input  wire       dp_stop,
    input  wire       dp_done,
    output reg        tx,
    output reg        tx_done,
    output wire       bit_end,
    output wire       last_bit
);
    reg [3:0] tick_cnt;
    reg [2:0] bit_cnt;
    reg [7:0] shreg;
    reg       par;

    // che bit cao theo số bit dữ liệu
    reg [7:0] mask;
    always @(*) begin
        case (data_bits)
            2'b00:   mask = 8'h1F;
            2'b01:   mask = 8'h3F;
            2'b10:   mask = 8'h7F;
            default: mask = 8'hFF;
        endcase
    end
    wire [7:0] dm = data & mask;

    // ---- cờ cho controller ----
    assign bit_end  = tick & (tick_cnt == 4'd15);
    assign last_bit = (bit_cnt == ({1'b0, data_bits} + 3'd4));   // N - 1

    // ---- đếm tick trong bit ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick_cnt <= 4'd0;
        end else if (dp_srst) begin
            tick_cnt <= 4'd0;
        end else if (dp_start) begin
            tick_cnt <= 4'd0;
        end else if (tick) begin
            tick_cnt <= tick_cnt + 4'd1;
        end else begin
            tick_cnt <= tick_cnt;
        end
    end

    // ---- đếm bit dữ liệu ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bit_cnt <= 3'd0;
        end else if (dp_srst) begin
            bit_cnt <= 3'd0;
        end else if (dp_first) begin
            bit_cnt <= 3'd0;
        end else if (dp_next) begin
            bit_cnt <= bit_cnt + 3'd1;
        end else begin
            bit_cnt <= bit_cnt;
        end
    end

    // ---- thanh ghi dịch ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shreg <= 8'd0;
        end else if (dp_srst) begin
            shreg <= 8'd0;
        end else if (dp_load) begin
            shreg <= dm;
        end else if (dp_next) begin
            shreg <= {1'b0, shreg[7:1]};
        end else begin
            shreg <= shreg;
        end
    end

    // ---- parity của dữ liệu ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            par <= 1'b0;
        end else if (dp_srst) begin
            par <= 1'b0;
        end else if (dp_load) begin
            par <= ^dm;
        end else begin
            par <= par;
        end
    end

    // ---- đường tx ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx <= 1'b1;
        end else if (dp_srst) begin
            tx <= 1'b1;
        end else if (dp_start) begin
            tx <= 1'b0;                     // start bit
        end else if (dp_first) begin
            tx <= shreg[0];
        end else if (dp_next) begin
            tx <= shreg[1];
        end else if (dp_par) begin
            tx <= par ^ ~parity_type;       // chẵn: par, lẻ: ~par
        end else if (dp_stop) begin
            tx <= 1'b1;                     // stop bit
        end else begin
            tx <= tx;
        end
    end

    // ---- tx_done ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_done <= 1'b1;
        end else if (dp_srst) begin
            tx_done <= 1'b1;
        end else if (dp_load) begin
            tx_done <= 1'b0;
        end else if (dp_done) begin
            tx_done <= 1'b1;
        end else begin
            tx_done <= tx_done;
        end
    end
endmodule

`default_nettype wire
