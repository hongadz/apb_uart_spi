`default_nettype none

// -----------------------------------------------------------------------------
// Lõi APB-UART (có thêm cổng trạng thái cho wrapper TT)
// -----------------------------------------------------------------------------
module apb_uart_core (
    input  wire        pclk,
    input  wire        presetn,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [11:0] paddr,
    input  wire [3:0]  pstrb,
    input  wire [31:0] pwdata,
    output wire        pready,
    output wire        pslverr,
    output reg  [31:0] prdata,
    input  wire        rx,
    input  wire        cts_n,
    output wire        tx,
    output wire        rts_n,
    output wire        irq,
    output wire        tx_done_o,
    output wire        rx_done_o,
    output wire        parity_err_o
);
    // ---------------- thanh ghi ----------------
    reg [7:0]  tx_data;
    reg [6:0]  cfg;          // [1:0] data_bits [2] stop_bits [3] parity_en [4] parity_type [5] tx_dis [6] rx_dis
    reg [15:0] baud;         // [11:0] div_int [15:12] div_frac
    reg [2:0]  ier;          // [0] tx_done_ie [1] rx_done_ie [2] err_ie
    reg [7:0]  rx_data;
    reg        rx_done;
    reg        parity_err;
    reg        frame_err;
    reg        overrun;
    reg        srst;         // xung soft reset, chu kỳ sau lệnh ghi CTRL.soft_rst
    reg        irq_q;
    reg        rts_n_q;

    wire       tx_done;
    wire       rx_busy;

    wire [1:0] data_bits   = cfg[1:0];
    wire       stop_bits   = cfg[2];
    wire       parity_en   = cfg[3];
    wire       parity_type = cfg[4];
    wire       tx_dis      = cfg[5];
    wire       rx_dis      = cfg[6];

    // ---------------- giải mã APB ----------------
    wire       access  = psel & penable;
    wire       wr      = access &  pwrite;
    wire       rd      = access & ~pwrite;
    wire [2:0] idx     = paddr[4:2];
    wire       addr_ok = (paddr[11:5] == 7'd0) && (paddr[1:0] == 2'd0) && (idx != 3'd7);

    wire sel_tx   = addr_ok && (idx == 3'd0);
    wire sel_rx   = addr_ok && (idx == 3'd1);
    wire sel_cfg  = addr_ok && (idx == 3'd2);
    wire sel_ctrl = addr_ok && (idx == 3'd3);
    wire sel_stat = addr_ok && (idx == 3'd4);
    wire sel_baud = addr_ok && (idx == 3'd5);
    wire sel_ier  = addr_ok && (idx == 3'd6);

    wire        ctrl_start  = pstrb[0] & pwdata[0];
    wire        ctrl_srst   = pstrb[1] & pwdata[8];
    wire        baud_lanes  = pstrb[0] | pstrb[1];
    wire [11:0] div_int_new = {pstrb[1] ? pwdata[11:8] : baud[11:8],
                               pstrb[0] ? pwdata[7:0]  : baud[7:0]};

    // ---------------- pslverr E1–E5 ----------------
    wire e1 = access & ~addr_ok;
    wire e2 = wr & (sel_rx | sel_stat);
    wire e3 = wr & ~tx_done & (sel_tx | (sel_ctrl & ctrl_start & ~ctrl_srst));
    wire e4 = wr & (~tx_done | rx_busy) & ((sel_cfg & pstrb[0]) | (sel_baud & baud_lanes));
    wire e5 = wr & sel_baud & (div_int_new == 12'd0);

    assign pslverr = e1 | e2 | e3 | e4 | e5;
    assign pready  = 1'b1;

    wire wr_ok    = wr & ~pslverr;
    wire srst_req = wr_ok & sel_ctrl & ctrl_srst;
    wire tx_start = wr_ok & sel_ctrl & ctrl_start & ~ctrl_srst & ~tx_dis;
    wire rd_rx    = rd & sel_rx;
    wire baud_clr = srst | (wr_ok & sel_baud & baud_lanes);

    // ---------------- đồng bộ đầu vào ----------------
    wire rx_s, cts_s;
    uart_sync2 #(.RST_VAL(1'b1)) u_sync_rx  (.clk(pclk), .rst_n(presetn), .d(rx),    .q(rx_s));
    uart_sync2 #(.RST_VAL(1'b1)) u_sync_cts (.clk(pclk), .rst_n(presetn), .d(cts_n), .q(cts_s));

    // ---------------- baud_gen ----------------
    wire tick;
    uart_baud_gen u_baud (
        .clk(pclk), .rst_n(presetn), .clr(baud_clr),
        .div_int(baud[11:0]), .div_frac(baud[15:12]), .tick(tick)
    );

    // ---------------- uart_tx ----------------
    uart_tx u_tx (
        .clk(pclk), .rst_n(presetn), .srst(srst), .tick(tick),
        .start(tx_start), .cts_s(cts_s), .data(tx_data),
        .data_bits(data_bits), .stop_bits(stop_bits),
        .parity_en(parity_en), .parity_type(parity_type),
        .tx(tx), .tx_done(tx_done)
    );

    // ---------------- uart_rx ----------------
    wire [7:0] rx_word;
    wire       rx_valid, rx_perr, rx_ferr;
    uart_rx u_rx (
        .clk(pclk), .rst_n(presetn), .srst(srst), .tick(tick),
        .rx_s(rx_s), .rx_en(~rx_dis),
        .data_bits(data_bits), .stop_bits(stop_bits),
        .parity_en(parity_en), .parity_type(parity_type),
        .data(rx_word), .rx_valid(rx_valid), .perr(rx_perr), .ferr(rx_ferr),
        .busy(rx_busy)
    );

    // ---------------- ghi thanh ghi, cờ RX ----------------
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            tx_data    <= 8'd0;
            cfg        <= 7'd0;
            baud       <= 16'h900D;
            ier        <= 3'd0;
            rx_data    <= 8'd0;
            rx_done    <= 1'b0;
            parity_err <= 1'b0;
            frame_err  <= 1'b0;
            overrun    <= 1'b0;
            srst       <= 1'b0;
        end else if (srst) begin
            tx_data    <= 8'd0;
            cfg        <= 7'd0;
            baud       <= 16'h900D;
            ier        <= 3'd0;
            rx_data    <= 8'd0;
            rx_done    <= 1'b0;
            parity_err <= 1'b0;
            frame_err  <= 1'b0;
            overrun    <= 1'b0;
            srst       <= 1'b0;
        end else begin
            srst <= srst_req;

            if (wr_ok & sel_tx  & pstrb[0]) tx_data <= pwdata[7:0];
            if (wr_ok & sel_cfg & pstrb[0]) cfg     <= pwdata[6:0];
            if (wr_ok & sel_ier & pstrb[0]) ier     <= pwdata[2:0];
            if (wr_ok & sel_baud) begin
                if (pstrb[0]) baud[7:0]  <= pwdata[7:0];
                if (pstrb[1]) baud[15:8] <= pwdata[15:8];
            end

            // đọc RXDATA xoá 4 cờ
            if (rd_rx) begin
                rx_done    <= 1'b0;
                parity_err <= 1'b0;
                frame_err  <= 1'b0;
                overrun    <= 1'b0;
            end
            // ký tự mới (ưu tiên hơn lệnh xoá ở cùng chu kỳ)
            if (rx_valid) begin
                if (rx_done && !rd_rx) begin
                    overrun <= 1'b1;            // giữ RXDATA cũ
                end else begin
                    rx_data    <= rx_word;
                    rx_done    <= 1'b1;
                    parity_err <= rx_perr;
                    frame_err  <= rx_ferr;
                end
            end
        end
    end

    // ---------------- irq, rts_n (từ flip-flop) ----------------
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            irq_q   <= 1'b0;
            rts_n_q <= 1'b1;
        end else if (srst) begin
            irq_q   <= 1'b0;
            rts_n_q <= 1'b1;
        end else begin
            irq_q   <= (ier[0] & tx_done)
                     | (ier[1] & rx_done)
                     | (ier[2] & (parity_err | frame_err | overrun));
            rts_n_q <= rx_dis | rx_done;
        end
    end
    assign irq   = irq_q;
    assign rts_n = rts_n_q;

    // ---------------- đọc ----------------
    wire [7:0] stat = {overrun, frame_err, rx_dis, tx_dis, rx_busy, parity_err, rx_done, tx_done};
    always @(*) begin
        prdata = 32'd0;
        if (rd && addr_ok) begin
            case (idx)
                3'd0:    prdata = {24'd0, tx_data};
                3'd1:    prdata = {24'd0, rx_data};
                3'd2:    prdata = {25'd0, cfg};
                3'd4:    prdata = {24'd0, stat};
                3'd5:    prdata = {16'd0, baud};
                3'd6:    prdata = {29'd0, ier};
                default: prdata = 32'd0;          // CTRL đọc trả 0
            endcase
        end
    end

    assign tx_done_o    = tx_done;
    assign rx_done_o    = rx_done;
    assign parity_err_o = parity_err;

    wire unused_bits = &{1'b0, pwdata[31:16], pstrb[3:2]};
endmodule

`default_nettype wire
