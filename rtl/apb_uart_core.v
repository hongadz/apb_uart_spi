`default_nettype none

// -----------------------------------------------------------------------------
// Lõi APB-UART (có thêm cổng trạng thái cho wrapper TT)
//   apb_slave ↔ uart_regs ↔ {uart_baud_gen, uart_tx, uart_rx}
//   rx, cts_n qua sync2 ở biên vào.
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
    output wire [31:0] prdata,
    input  wire        rx,
    input  wire        cts_n,
    output wire        tx,
    output wire        rts_n,
    output wire        irq,
    output wire        tx_done_o,
    output wire        rx_done_o,
    output wire        parity_err_o
);
    // ---------------- giao tiếp APB ----------------
    wire        wr_en, rd_en, reg_err;
    wire [11:0] addr;
    wire [3:0]  strb;
    wire [31:0] wdata, reg_rdata;

    apb_slave u_apb (
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
        .pready(pready), .pslverr(pslverr), .prdata(prdata),
        .wr_en(wr_en), .rd_en(rd_en), .addr(addr), .strb(strb), .wdata(wdata),
        .reg_rdata(reg_rdata), .reg_err(reg_err)
    );

    // ---------------- thanh ghi ----------------
    wire [7:0]  tx_data, rx_word;
    wire [1:0]  data_bits;
    wire        stop_bits, parity_en, parity_type, rx_en;
    wire        tx_start, srst, baud_clr;
    wire [11:0] div_int;
    wire [3:0]  div_frac;
    wire        tx_done, rx_busy, rx_valid, rx_perr, rx_ferr;
    wire        rx_done, parity_err;

    uart_regs u_regs (
        .clk(pclk), .rst_n(presetn),
        .wr_en(wr_en), .rd_en(rd_en), .addr(addr), .wdata(wdata), .strb(strb),
        .rdata(reg_rdata), .reg_err(reg_err),
        .tx_done(tx_done), .rx_busy(rx_busy), .rx_valid(rx_valid),
        .rx_word(rx_word), .rx_perr(rx_perr), .rx_ferr(rx_ferr),
        .tx_data(tx_data), .data_bits(data_bits), .stop_bits(stop_bits),
        .parity_en(parity_en), .parity_type(parity_type), .rx_en(rx_en),
        .tx_start(tx_start), .srst(srst), .baud_clr(baud_clr),
        .div_int(div_int), .div_frac(div_frac),
        .irq(irq), .rts_n(rts_n), .rx_done(rx_done), .parity_err(parity_err)
    );

    // ---------------- đồng bộ đầu vào ----------------
    // rx reset về 0: sau reset bộ thu chỉ bật armed khi chân rx thật sự = 1, không bắt nhầm giữa khung đang chạy
    wire rx_s, cts_s;
    sync2 #(.RST_VAL(1'b0)) u_sync_rx  (.clk(pclk), .rst_n(presetn), .d(rx),    .q(rx_s));
    sync2 #(.RST_VAL(1'b1)) u_sync_cts (.clk(pclk), .rst_n(presetn), .d(cts_n), .q(cts_s));

    // ---------------- baud_gen ----------------
    wire tick;
    uart_baud_gen u_baud (
        .clk(pclk), .rst_n(presetn), .clr(baud_clr),
        .div_int(div_int), .div_frac(div_frac), .tick(tick)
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
    uart_rx u_rx (
        .clk(pclk), .rst_n(presetn), .srst(srst), .tick(tick),
        .rx_s(rx_s), .rx_en(rx_en),
        .data_bits(data_bits), .stop_bits(stop_bits),
        .parity_en(parity_en), .parity_type(parity_type),
        .data(rx_word), .rx_valid(rx_valid), .perr(rx_perr), .ferr(rx_ferr),
        .busy(rx_busy)
    );

    assign tx_done_o    = tx_done;
    assign rx_done_o    = rx_done;
    assign parity_err_o = parity_err;
endmodule

`default_nettype wire
