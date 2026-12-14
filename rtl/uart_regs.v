// -----------------------------------------------------------------------------
// uart_regs — 7 thanh ghi, giải mã địa chỉ, pslverr E1–E5, cờ RX, irq, rts_n
//   0x00 TXDATA  0x04 RXDATA  0x08 CFG  0x0C CTRL  0x10 STAT  0x14 BAUD  0x18 IER
//   Lệnh ghi lỗi không đổi thanh ghi nào. soft_rst: xung srst 1 chu kỳ sau
//   lệnh ghi, trong chu kỳ đó mọi thanh ghi về giá trị reset.
// -----------------------------------------------------------------------------
module uart_regs (
    input  wire        clk,
    input  wire        rst_n,
    // từ apb_slave
    input  wire        wr_en,
    input  wire        rd_en,
    input  wire [11:0] addr,
    input  wire [31:0] wdata,
    input  wire [3:0]  strb,
    output reg  [31:0] rdata,
    output wire        reg_err,
    // từ lõi UART
    input  wire        tx_done,
    input  wire        rx_busy,
    input  wire        rx_valid,
    input  wire [7:0]  rx_word,
    input  wire        rx_perr,
    input  wire        rx_ferr,
    // tới lõi UART
    output reg  [7:0]  tx_data,
    output wire [1:0]  data_bits,
    output wire        stop_bits,
    output wire        parity_en,
    output wire        parity_type,
    output wire        rx_en,
    output wire        tx_start,
    output reg         srst,
    output wire        baud_clr,
    output wire [11:0] div_int,
    output wire [3:0]  div_frac,
    // ra chân
    output wire        irq,
    output wire        rts_n,
    output reg         rx_done,
    output reg         parity_err
);
    // ---------------- thanh ghi ----------------
    reg [6:0]  cfg;          // [1:0] data_bits [2] stop_bits [3] parity_en [4] parity_type [5] tx_dis [6] rx_dis
    reg [15:0] baud;         // [11:0] div_int [15:12] div_frac
    reg [2:0]  ier;          // [0] tx_done_ie [1] rx_done_ie [2] err_ie
    reg [7:0]  rx_data;
    reg        frame_err;
    reg        overrun;
    reg        irq_q;
    reg        rts_n_q;

    wire tx_dis = cfg[5];
    wire rx_dis = cfg[6];

    assign data_bits   = cfg[1:0];
    assign stop_bits   = cfg[2];
    assign parity_en   = cfg[3];
    assign parity_type = cfg[4];
    assign rx_en       = ~rx_dis;
    assign div_int     = baud[11:0];
    assign div_frac    = baud[15:12];

    // ---------------- giải mã địa chỉ ----------------
    wire       access  = wr_en | rd_en;
    wire [2:0] idx     = addr[4:2];
    wire       addr_ok = (addr[11:5] == 7'd0) && (addr[1:0] == 2'd0) && (idx != 3'd7);

    wire sel_tx   = addr_ok && (idx == 3'd0);
    wire sel_rx   = addr_ok && (idx == 3'd1);
    wire sel_cfg  = addr_ok && (idx == 3'd2);
    wire sel_ctrl = addr_ok && (idx == 3'd3);
    wire sel_stat = addr_ok && (idx == 3'd4);
    wire sel_baud = addr_ok && (idx == 3'd5);
    wire sel_ier  = addr_ok && (idx == 3'd6);

    wire        ctrl_start  = strb[0] & wdata[0];
    wire        ctrl_srst   = strb[1] & wdata[8];
    wire        baud_lanes  = strb[0] | strb[1];
    wire [11:0] div_int_new = {strb[1] ? wdata[11:8] : baud[11:8],
                               strb[0] ? wdata[7:0]  : baud[7:0]};

    // ---------------- pslverr E1–E5 ----------------
    wire e1 = access & ~addr_ok;
    wire e2 = wr_en & (sel_rx | sel_stat);
    wire e3 = wr_en & ~tx_done & ((sel_tx & strb[0]) | (sel_ctrl & ctrl_start & ~ctrl_srst));
    wire e4 = wr_en & (~tx_done | rx_busy) & ((sel_cfg & strb[0]) | (sel_baud & baud_lanes));
    wire e5 = wr_en & sel_baud & (div_int_new == 12'd0);

    assign reg_err = e1 | e2 | e3 | e4 | e5;

    // ---------------- lệnh ----------------
    wire wr_ok    = wr_en & ~reg_err;
    wire srst_req = wr_ok & sel_ctrl & ctrl_srst;
    wire rd_rx    = rd_en & sel_rx;
    wire rx_new   = rx_valid & ~(rx_done & ~rd_rx);    // nhận ký tự mới
    wire rx_ovr   = rx_valid &  rx_done & ~rd_rx;      // tràn: giữ RXDATA cũ

    assign tx_start = wr_ok & sel_ctrl & ctrl_start & ~ctrl_srst & ~tx_dis;
    assign baud_clr = srst | (wr_ok & sel_baud & baud_lanes);

    // ---------------- ghi thanh ghi ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_data <= 8'd0;
        end else if (srst) begin
            tx_data <= 8'd0;
        end else if (wr_ok & sel_tx & strb[0]) begin
            tx_data <= wdata[7:0];
        end else begin
            tx_data <= tx_data;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg <= 7'd0;
        end else if (srst) begin
            cfg <= 7'd0;
        end else if (wr_ok & sel_cfg & strb[0]) begin
            cfg <= wdata[6:0];
        end else begin
            cfg <= cfg;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ier <= 3'd0;
        end else if (srst) begin
            ier <= 3'd0;
        end else if (wr_ok & sel_ier & strb[0]) begin
            ier <= wdata[2:0];
        end else begin
            ier <= ier;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            baud[7:0] <= 8'h0D;
        end else if (srst) begin
            baud[7:0] <= 8'h0D;
        end else if (wr_ok & sel_baud & strb[0]) begin
            baud[7:0] <= wdata[7:0];
        end else begin
            baud[7:0] <= baud[7:0];
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            baud[15:8] <= 8'h90;
        end else if (srst) begin
            baud[15:8] <= 8'h90;
        end else if (wr_ok & sel_baud & strb[1]) begin
            baud[15:8] <= wdata[15:8];
        end else begin
            baud[15:8] <= baud[15:8];
        end
    end

    // xung soft reset, chu kỳ sau lệnh ghi CTRL.soft_rst
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            srst <= 1'b0;
        end else if (srst) begin
            srst <= 1'b0;
        end else begin
            srst <= srst_req;
        end
    end

    // ---------------- RXDATA và cờ RX ----------------
    // Ký tự mới thắng lệnh đọc xoá cờ ở cùng chu kỳ.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_data <= 8'd0;
        end else if (srst) begin
            rx_data <= 8'd0;
        end else if (rx_new) begin
            rx_data <= rx_word;
        end else begin
            rx_data <= rx_data;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_done <= 1'b0;
        end else if (srst) begin
            rx_done <= 1'b0;
        end else if (rx_new) begin
            rx_done <= 1'b1;
        end else if (rd_rx) begin
            rx_done <= 1'b0;
        end else begin
            rx_done <= rx_done;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            parity_err <= 1'b0;
        end else if (srst) begin
            parity_err <= 1'b0;
        end else if (rx_new) begin
            parity_err <= rx_perr;
        end else if (rd_rx) begin
            parity_err <= 1'b0;
        end else begin
            parity_err <= parity_err;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            frame_err <= 1'b0;
        end else if (srst) begin
            frame_err <= 1'b0;
        end else if (rx_new) begin
            frame_err <= rx_ferr;
        end else if (rd_rx) begin
            frame_err <= 1'b0;
        end else begin
            frame_err <= frame_err;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            overrun <= 1'b0;
        end else if (srst) begin
            overrun <= 1'b0;
        end else if (rx_ovr) begin
            overrun <= 1'b1;
        end else if (rd_rx) begin
            overrun <= 1'b0;
        end else begin
            overrun <= overrun;
        end
    end

    // ---------------- irq, rts_n (từ flip-flop) ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            irq_q <= 1'b0;
        end else if (srst) begin
            irq_q <= 1'b0;
        end else begin
            irq_q <= (ier[0] & tx_done)
                   | (ier[1] & rx_done)
                   | (ier[2] & (parity_err | frame_err | overrun));
        end
    end

    // rts_n_q = 1 trong reset, tới sườn lên đầu tiên sau reset, và trong 2 chu kỳ reset mềm;
    // ngoài các khoảng đó rts_n = rx_dis | rx_done cùng chu kỳ với STAT (đặc tả 6.4, ap_rts_eq).
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rts_n_q <= 1'b1;
        end else begin
            rts_n_q <= srst_req | srst;
        end
    end

    assign irq   = irq_q;
    assign rts_n = rts_n_q | rx_dis | rx_done;

    // ---------------- đọc ----------------
    wire [7:0] stat = {overrun, frame_err, rx_dis, tx_dis, rx_busy, parity_err, rx_done, tx_done};

    // apb_slave đã che prdata bằng rd_en, ở đây chỉ cần chặn địa chỉ sai
    always @(*) begin
        if (addr_ok) begin
            case (idx)
                3'd0:    rdata = {24'd0, tx_data};
                3'd1:    rdata = {24'd0, rx_data};
                3'd2:    rdata = {25'd0, cfg};
                3'd4:    rdata = {24'd0, stat};
                3'd5:    rdata = {16'd0, baud};
                3'd6:    rdata = {29'd0, ier};
                default: rdata = 32'd0;          // CTRL đọc trả 0; idx 7 bị addr_ok chặn
            endcase
        end else begin
            rdata = 32'd0;
        end
    end

    wire unused_bits = &{1'b0, wdata[31:16], strb[3:2]};
endmodule

