`default_nettype none

// -----------------------------------------------------------------------------
// uart_rx_dp — datapath của bộ thu (FSMD)
//   tick_cnt: đếm tick trong bit; xoá ở tick thấy sườn start,
//             lấy mẫu khi 7→8 (giữa bit), sang bit khi 15→0
//   bit_cnt : chỉ số bit dữ liệu
//   par_acc : XOR các bit dữ liệu đã nhận
//   armed   : đã thấy rx = 1 ở IDLE (chống bắt lại khi đường dây giữ 0)
//   data, perr, ferr, rx_valid, busy: kết quả ra
// -----------------------------------------------------------------------------
module uart_rx_dp (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick,
    input  wire       rx_s,
    input  wire [1:0] data_bits,
    input  wire       parity_type,
    input  wire       dp_srst,
    input  wire       dp_abort,
    input  wire       dp_arm,
    input  wire       dp_cnt_clr,
    input  wire       dp_accept,
    input  wire       dp_bit_clr,
    input  wire       dp_sample_data,
    input  wire       dp_next_bit,
    input  wire       dp_sample_par,
    input  wire       dp_sample_stop,
    input  wire       dp_done,
    output reg  [7:0] data,         // rx_data[7:N] = 0
    output reg        rx_valid,     // xung 1 chu kỳ khi khung xong
    output reg        perr,
    output reg        ferr,
    output reg        busy,
    output reg        armed,
    output wire       samp,
    output wire       bit_end,
    output wire       last_bit
);
    reg [3:0] tick_cnt;
    reg [2:0] bit_cnt;
    reg       par_acc;

    // ---- cờ cho controller ----
    assign samp     = tick & (tick_cnt == 4'd7);
    assign bit_end  = tick & (tick_cnt == 4'd15);
    assign last_bit = (bit_cnt == ({1'b0, data_bits} + 3'd4));

    // data với bit bit_cnt được đặt / xoá
    wire [7:0] bit_sel  = 8'd1 << bit_cnt;
    wire [7:0] data_set = data |  bit_sel;
    wire [7:0] data_clr = data & ~bit_sel;

    wire clr_all = dp_srst | dp_abort;

    // ---- đếm tick trong bit ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick_cnt <= 4'd0;
        end else if (clr_all) begin
            tick_cnt <= 4'd0;
        end else if (dp_cnt_clr) begin
            // tick thấy sườn start là tick 1: lấy mẫu ở tick 8 tính từ sườn (đặc tả 6.2)
            tick_cnt <= 4'd1;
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
        end else if (clr_all) begin
            bit_cnt <= 3'd0;
        end else if (dp_bit_clr) begin
            bit_cnt <= 3'd0;
        end else if (dp_next_bit) begin
            bit_cnt <= bit_cnt + 3'd1;
        end else begin
            bit_cnt <= bit_cnt;
        end
    end

    // ---- parity tích luỹ ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            par_acc <= 1'b0;
        end else if (clr_all) begin
            par_acc <= 1'b0;
        end else if (dp_accept) begin
            par_acc <= 1'b0;
        end else if (dp_sample_data) begin
            par_acc <= par_acc ^ rx_s;
        end else begin
            par_acc <= par_acc;
        end
    end

    // ---- armed ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            armed <= 1'b0;
        end else if (clr_all) begin
            armed <= 1'b0;
        end else if (dp_arm) begin
            armed <= 1'b1;
        end else if (dp_done) begin
            armed <= rx_s;              // mẫu giữa stop bit cuối
        end else begin
            armed <= armed;
        end
    end

    // ---- busy ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy <= 1'b0;
        end else if (clr_all) begin
            busy <= 1'b0;
        end else if (dp_accept) begin
            busy <= 1'b1;               // start hợp lệ
        end else if (rx_valid) begin
            busy <= 1'b0;               // cùng chu kỳ rx_done lên 1 trong uart_regs
        end else begin
            busy <= busy;
        end
    end

    // ---- rx_valid: xung 1 chu kỳ ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_valid <= 1'b0;
        end else if (clr_all) begin
            rx_valid <= 1'b0;
        end else if (dp_done) begin
            rx_valid <= 1'b1;
        end else begin
            rx_valid <= 1'b0;
        end
    end

    // ---- dữ liệu (rx_dis giữ kết quả cũ, soft reset xoá) ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data <= 8'd0;
        end else if (dp_srst) begin
            data <= 8'd0;
        end else if (dp_abort) begin
            data <= data;
        end else if (dp_accept) begin
            data <= 8'd0;
        end else if (dp_sample_data) begin
            if (rx_s) begin
                data <= data_set;
            end else begin
                data <= data_clr;
            end
        end else begin
            data <= data;
        end
    end

    // ---- lỗi parity: chẵn thì XOR(dữ liệu, parity) phải = 0; lẻ phải = 1 ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            perr <= 1'b0;
        end else if (dp_srst) begin
            perr <= 1'b0;
        end else if (dp_abort) begin
            perr <= perr;
        end else if (dp_accept) begin
            perr <= 1'b0;
        end else if (dp_sample_par) begin
            perr <= par_acc ^ rx_s ^ ~parity_type;
        end else begin
            perr <= perr;
        end
    end

    // ---- lỗi khung: có stop bit bằng 0 ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ferr <= 1'b0;
        end else if (dp_srst) begin
            ferr <= 1'b0;
        end else if (dp_abort) begin
            ferr <= ferr;
        end else if (dp_accept) begin
            ferr <= 1'b0;
        end else if (dp_sample_stop) begin
            ferr <= ferr | ~rx_s;
        end else begin
            ferr <= ferr;
        end
    end
endmodule

`default_nettype wire
