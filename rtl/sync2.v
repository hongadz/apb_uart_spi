`default_nettype none

// -----------------------------------------------------------------------------
// sync2 — đồng bộ 2 flip-flop cho một đầu vào không đồng bộ
//   Đặt ngay ở biên vào; d nối thẳng từ cổng, không có logic tổ hợp phía trước.
//   Không có enable, không có soft reset.
// -----------------------------------------------------------------------------
module sync2 #(
    parameter [0:0] RST_VAL = 1'b1
) (
    input  wire clk,
    input  wire rst_n,
    input  wire d,
    output wire q
);
    reg s1, s2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1 <= RST_VAL;
            s2 <= RST_VAL;
        end else begin
            s1 <= d;
            s2 <= s1;
        end
    end

    assign q = s2;
endmodule

`default_nettype wire
