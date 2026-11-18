`default_nettype none

// -----------------------------------------------------------------------------
// Bộ sinh baud phân số
//   Mỗi chu kỳ tick dài L = div_int + carry chu kỳ pclk,
//   carry = 1 khi acc + div_frac >= 16; tại mỗi tick acc <= (acc + div_frac) mod 16.
//   16 tick liên tiếp dài đúng 16*div_int + div_frac = 16*D chu kỳ pclk.
// -----------------------------------------------------------------------------
module uart_baud_gen (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clr,        // xoá bộ đếm (soft reset, ghi BAUD)
    input  wire [11:0] div_int,
    input  wire [3:0]  div_frac,
    output reg         tick
);
    reg  [11:0] cnt;
    reg  [3:0]  acc;
    wire [4:0]  sum  = {1'b0, acc} + {1'b0, div_frac};
    wire [12:0] last = {1'b0, div_int} + {12'd0, sum[4]} - 13'd1;   // L - 1
    wire        hit  = ({1'b0, cnt} >= last);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt  <= 12'd0;
            acc  <= 4'd0;
            tick <= 1'b0;
        end else if (clr) begin
            cnt  <= 12'd0;
            acc  <= 4'd0;
            tick <= 1'b0;
        end else if (hit) begin
            cnt  <= 12'd0;
            acc  <= sum[3:0];
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 12'd1;
            tick <= 1'b0;
        end
    end
endmodule

`default_nettype wire
