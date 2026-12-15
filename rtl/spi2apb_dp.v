// -----------------------------------------------------------------------------
// spi2apb_dp — datapath của cầu SPI → APB (FSMD)
//   Phát hiện sườn SCLK, bộ đếm bit (bão hoà 56), một thanh ghi dịch DATA_W bit
//   dùng chung cho MOSI vào và MISO ra, byte lệnh, cờ lỗi, thanh ghi APB.
//
//   Thanh ghi dịch sr (kiểu SPI cổ điển: dịch trái, MSB ra, MOSI vào LSB):
//     CMD  : dịch byte lệnh vào; ở sườn lên thứ 8 chốt lệnh và xoá sr.
//     PAD  : giữ. Lệnh đọc: nạp prdata[DATA_W-1:0] khi giao dịch APB xong.
//     DATA : chỉ DATA_W bit cuối của pha (bit 48 − DATA_W … 47) dùng sr: sườn
//            xuống phát sr[DATA_W-1] ra MISO, sườn lên dịch MOSI vào; sau đó
//            sr = pwdata[DATA_W-1:0], lệnh ghi phát APB. Các bit DATA trước cửa
//            sổ: MISO = 0, MOSI bỏ qua.
//     STAT : giữ (pwdata ổn định trong giao dịch ghi).
//   Lệnh ghi hoặc lệnh lỗi: sr = 0 sau byte lệnh nên MISO = 0 trong pha DATA.
//   sr reset về 0 theo presetn như mọi flip-flop khác (đặc tả: presetn tác động không đồng bộ).
//
//   DATA_W = 32: cầu đầy đủ 32 bit. DATA_W < 32 chỉ đúng khi slave luôn trả
//   prdata[31:DATA_W] = 0 và bỏ qua pwdata[31:DATA_W] (pwdata[31:DATA_W] = 0).
//   uart_regs thoả điều kiện này với DATA_W = 16 (thanh ghi rộng nhất là BAUD).
// -----------------------------------------------------------------------------
module spi2apb_dp #(
    parameter integer DATA_W = 32
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        sclk_s,
    input  wire        mosi_s,
    input  wire [31:0] prdata,
    input  wire        pslverr,
    input  wire        dp_clr,
    input  wire        dp_cnt,
    input  wire        dp_shift,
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
    output wire        cmd_ok_nx,
    output wire        cmd_rd_nx,
    output reg         cmd_rw,
    output reg         cmd_err,
    output reg         miso_q,
    output reg         psel,
    output reg         penable,
    output wire        pwrite,
    output wire [11:0] paddr,
    output wire [3:0]  pstrb,
    output wire [31:0] pwdata
);
    reg        sclk_d;
    reg [DATA_W-1:0] sr;
    reg [3:0]  addr_q;      // paddr[5:2]
    reg        err_q;       // pslverr của giao dịch APB trong khung

    wire [7:0] cmd_nx = {sr[6:0], mosi_s};   // byte lệnh ở sườn lên thứ 8

    assign sclk_rise = sclk_s & ~sclk_d;
    assign sclk_fall = ~sclk_s & sclk_d;
    assign cmd_ok_nx = (cmd_nx[6:4] == 3'b000);
    assign cmd_rd_nx = ~cmd_nx[7];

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
        end else if (dp_cnt) begin
            bit_cnt <= bit_cnt + 6'd1;
        end else begin
            bit_cnt <= bit_cnt;
        end
    end

    // thanh ghi dịch dùng chung
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sr <= {DATA_W{1'b0}};
        end else if (dp_cmd) begin
            sr <= {DATA_W{1'b0}};
        end else if (dp_shift) begin
            sr <= {sr[DATA_W-2:0], mosi_s};
        end else if (dp_apb_end && !pwrite) begin
            sr <= prdata[DATA_W-1:0];
        end else begin
            sr <= sr;
        end
    end

    // byte lệnh: chỉ được dùng sau sườn lên thứ 8 của khung hiện tại, không cần xoá khi cs_n = 1
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_rw <= 1'b0;
        end else if (dp_cmd) begin
            cmd_rw <= cmd_nx[7];
        end else begin
            cmd_rw <= cmd_rw;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cmd_err <= 1'b0;
        end else if (dp_cmd) begin
            cmd_err <= ~cmd_ok_nx;
        end else begin
            cmd_err <= cmd_err;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            addr_q <= 4'd0;
        end else if (dp_cmd) begin
            addr_q <= cmd_nx[3:0];
        end else begin
            addr_q <= addr_q;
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
            miso_q <= 1'b0;
        end else if (dp_clr) begin
            miso_q <= 1'b0;
        end else if (dp_miso_sh) begin
            miso_q <= sr[DATA_W-1];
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

    // ---------------- APB master: {psel, penable} là trạng thái ----------------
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

    // pwrite = byte lệnh đã chốt (chỉ có nghĩa khi psel = 1); ghi luôn đủ 4 byte
    assign pwrite = cmd_rw;
    assign pstrb  = 4'hF;
    assign paddr  = {6'd0, addr_q, 2'b00};

    generate
        if (DATA_W < 32) begin : g_narrow
            assign pwdata = {{(32 - DATA_W){1'b0}}, sr};
            wire unused_prdata = &{1'b0, prdata[31:DATA_W]};
        end else begin : g_full
            assign pwdata = sr;
        end
    endgenerate
endmodule
