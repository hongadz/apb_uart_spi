`default_nettype none

// -----------------------------------------------------------------------------
// spi2apb_dp — datapath của cầu SPI → APB (FSMD)
//   Phát hiện sườn SCLK, bộ đếm bit (bão hoà 56), thanh ghi dịch MOSI/MISO,
//   byte lệnh, cờ lỗi, và các thanh ghi ra bus APB.
//   Thứ tự ưu tiên: yêu cầu APB mới thắng việc kết thúc giao dịch cũ ở
//   psel/penable; cs_n = 1 thắng việc nạp prdata/pslverr.
// -----------------------------------------------------------------------------
module spi2apb_dp (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        sclk_s,
    input  wire        mosi_s,
    input  wire [31:0] prdata,
    input  wire        pslverr,
    input  wire        dp_clr,
    input  wire        dp_shift_in,
    input  wire        dp_cmd,
    input  wire        req_rd,
    input  wire        req_wr,
    input  wire        dp_penable,
    input  wire        dp_apb_end,
    input  wire        dp_miso_sh,
    input  wire        dp_miso_ce,
    input  wire        dp_miso_pe,
    input  wire        dp_miso_0,
    output wire        sclk_rise,
    output wire        sclk_fall,
    output reg  [5:0]  bit_cnt,
    output wire [5:0]  cnt_next,
    output wire        cmd_ok_nx,
    output wire        cmd_rd_nx,
    output reg         cmd_rw,
    output reg         cmd_err,
    output reg         miso_q,
    output reg         psel,
    output reg         penable,
    output reg         pwrite,
    output reg  [11:0] paddr,
    output reg  [3:0]  pstrb,
    output reg  [31:0] pwdata
);
    reg        sclk_d;
    reg [31:0] in_sr;
    reg [31:0] out_sr;
    reg        err_q;       // pslverr của giao dịch APB trong khung

    wire [31:0] in_next = {in_sr[30:0], mosi_s};

    assign sclk_rise = sclk_s & ~sclk_d;
    assign sclk_fall = ~sclk_s & sclk_d;
    assign cnt_next  = bit_cnt + 6'd1;
    assign cmd_ok_nx = (in_next[6:4] == 3'b000);
    assign cmd_rd_nx = ~in_next[7];

    wire req = req_rd | req_wr;

    // ---------------- SPI ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sclk_d <= 1'b0;
        end else begin
            sclk_d <= sclk_s;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bit_cnt <= 6'd0;
        end else if (dp_clr) begin
            bit_cnt <= 6'd0;
        end else if (dp_shift_in) begin
            bit_cnt <= cnt_next;
        end else begin
            bit_cnt <= bit_cnt;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_sr <= 32'd0;
        end else if (dp_shift_in) begin
            in_sr <= in_next;
        end else begin
            in_sr <= in_sr;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_rw <= 1'b0;
        end else if (dp_clr) begin
            cmd_rw <= 1'b0;
        end else if (dp_cmd) begin
            cmd_rw <= in_next[7];
        end else begin
            cmd_rw <= cmd_rw;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_err <= 1'b0;
        end else if (dp_clr) begin
            cmd_err <= 1'b0;
        end else if (dp_cmd) begin
            cmd_err <= ~cmd_ok_nx;
        end else begin
            cmd_err <= cmd_err;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            err_q <= 1'b0;
        end else if (dp_clr) begin
            err_q <= 1'b0;
        end else if (dp_apb_end) begin
            err_q <= pslverr;
        end else begin
            err_q <= err_q;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_sr <= 32'd0;
        end else if (dp_clr) begin
            out_sr <= 32'd0;
        end else if (dp_miso_sh) begin
            out_sr <= {out_sr[30:0], 1'b0};
        end else if (dp_apb_end && !pwrite) begin
            out_sr <= prdata;
        end else begin
            out_sr <= out_sr;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            miso_q <= 1'b0;
        end else if (dp_clr) begin
            miso_q <= 1'b0;
        end else if (dp_miso_sh) begin
            miso_q <= out_sr[31];
        end else if (dp_miso_ce) begin
            miso_q <= cmd_err;
        end else if (dp_miso_pe) begin
            miso_q <= err_q;
        end else if (dp_miso_0) begin
            miso_q <= 1'b0;
        end else begin
            miso_q <= miso_q;
        end
    end

    // ---------------- APB master ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            psel <= 1'b0;
        end else if (req) begin
            psel <= 1'b1;
        end else if (dp_apb_end) begin
            psel <= 1'b0;
        end else begin
            psel <= psel;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            penable <= 1'b0;
        end else if (req) begin
            penable <= 1'b0;
        end else if (dp_penable) begin
            penable <= 1'b1;
        end else if (dp_apb_end) begin
            penable <= 1'b0;
        end else begin
            penable <= penable;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pwrite <= 1'b0;
        end else if (req_rd) begin
            pwrite <= 1'b0;
        end else if (req_wr) begin
            pwrite <= 1'b1;
        end else begin
            pwrite <= pwrite;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pstrb <= 4'd0;
        end else if (req_rd) begin
            pstrb <= 4'd0;
        end else if (req_wr) begin
            pstrb <= 4'hF;
        end else begin
            pstrb <= pstrb;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pwdata <= 32'd0;
        end else if (req_rd) begin
            pwdata <= 32'd0;
        end else if (req_wr) begin
            pwdata <= in_next;
        end else begin
            pwdata <= pwdata;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            paddr <= 12'd0;
        end else if (dp_cmd) begin
            paddr <= {6'd0, in_next[3:0], 2'b00};
        end else begin
            paddr <= paddr;
        end
    end
endmodule

`default_nettype wire
