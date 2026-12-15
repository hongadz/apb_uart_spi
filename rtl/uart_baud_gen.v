// -----------------------------------------------------------------------------
// Bộ sinh baud phân số (datapath thuần, không FSM)
//   Mỗi chu kỳ tick dài L = div_int + carry chu kỳ pclk,
//   carry = 1 khi acc + div_frac >= 16; tại mỗi tick acc <= (acc + div_frac) mod 16.
//   16 tick liên tiếp dài đúng 16*div_int + div_frac = 16*D chu kỳ pclk.
//   tick là xung cho phép rộng 1 chu kỳ pclk, không phải clock.
//
//   Đếm lùi: ở chu kỳ thứ j (0 … L − 1) của một chu kỳ tick, cur = div_int − j.
//   Chu kỳ cuối j = L − 1 ⇔ cur = 1 − carry, nên chỉ cần dò cur[11:1] = 0 và
//   so cur[0] với carry, không cần bộ cộng div_int + carry − 1 và bộ so sánh >=.
//   first = 1 ở chu kỳ đầu (sau reset, clr, tick): cur lấy thẳng div_int, nên
//   giá trị mới ghi vào BAUD có hiệu lực ngay sau clr (rem vẫn reset về 0 theo presetn).
//   div_int, div_frac chỉ đổi cùng chu kỳ với clr (ghi BAUD, soft reset), và
//   div_int = 0 bị E5 chặn, nên L không đổi trong một chu kỳ tick.
// -----------------------------------------------------------------------------
module uart_baud_gen (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clr,        // xoá bộ đếm (soft reset, ghi BAUD)
    input  wire [11:0] div_int,
    input  wire [3:0]  div_frac,
    output reg         tick
);
    reg  [11:0] rem;       // div_int − j − 1 sau chu kỳ thứ j
    reg         first;     // chu kỳ đầu của một chu kỳ tick
    reg  [3:0]  acc;
    wire [4:0]  sum   = {1'b0, acc} + {1'b0, div_frac};
    wire        carry = sum[4];
    wire [11:0] cur   = first ? div_int : rem;
    wire        hit   = (cur[11:1] == 11'd0) & (cur[0] == ~carry);

    // bộ đếm lùi chu kỳ pclk: luôn nạp cur − 1, first = 1 che giá trị khi bắt đầu chu kỳ mới
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rem <= 12'd0;
        end else begin
            rem <= cur - 12'd1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            first <= 1'b1;
        end else if (clr) begin
            first <= 1'b1;
        end else begin
            first <= hit;
        end
    end

    // bộ tích luỹ phần lẻ
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc <= 4'd0;
        end else if (clr) begin
            acc <= 4'd0;
        end else if (hit) begin
            acc <= sum[3:0];
        end else begin
            acc <= acc;
        end
    end

    // xung tick
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick <= 1'b0;
        end else if (clr) begin
            tick <= 1'b0;
        end else if (hit) begin
            tick <= 1'b1;
        end else begin
            tick <= 1'b0;
        end
    end
endmodule
