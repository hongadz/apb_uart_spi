// -----------------------------------------------------------------------------
// Wrapper Tiny Tapeout
// -----------------------------------------------------------------------------
module tt_um_hust_apb_uart (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire        psel, penable, pwrite, pready, pslverr;
    wire [11:0] paddr;
    wire [3:0]  pstrb;
    wire [31:0] pwdata, prdata;
    wire        tx, rts_n, irq, spi_miso, tx_done, rx_done, parity_err;

    // uart_regs chỉ dùng pwdata[15:0] và luôn trả prdata[31:16] = 0, nên thanh
    // ghi dịch của cầu chỉ cần 16 bit; khung SPI ở chân giữ nguyên.
    spi2apb #(.DATA_W(16)) u_spi2apb (
        .pclk(clk), .presetn(rst_n),
        .spi_cs_n(ui_in[2]), .spi_sclk(ui_in[3]), .spi_mosi(ui_in[4]), .spi_miso(spi_miso),
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
        .prdata(prdata), .pready(pready), .pslverr(pslverr)
    );

    apb_uart_core u_uart (
        .pclk(clk), .presetn(rst_n),
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
        .pready(pready), .pslverr(pslverr), .prdata(prdata),
        .rx(ui_in[0]), .cts_n(ui_in[1]), .tx(tx), .rts_n(rts_n), .irq(irq),
        .tx_done_o(tx_done), .rx_done_o(rx_done), .parity_err_o(parity_err)
    );

    assign uo_out  = {1'b0 /* scan_out */, irq, parity_err, rx_done, tx_done, spi_miso, rts_n, tx};
    assign uio_out = 8'd0;
    assign uio_oe  = 8'd0;

    wire unused_pins = &{1'b0, ui_in[7:5], uio_in, ena};
endmodule

