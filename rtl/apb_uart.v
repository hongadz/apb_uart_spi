`default_nettype none

// -----------------------------------------------------------------------------
// apb_uart — module chấm điểm, tên và cổng đúng đặc tả mục 2
// -----------------------------------------------------------------------------
module apb_uart (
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
    output wire        irq
);
    wire unused_tx_done, unused_rx_done, unused_parity_err;

    apb_uart_core u_core (
        .pclk(pclk), .presetn(presetn),
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
        .pready(pready), .pslverr(pslverr), .prdata(prdata),
        .rx(rx), .cts_n(cts_n), .tx(tx), .rts_n(rts_n), .irq(irq),
        .tx_done_o(unused_tx_done), .rx_done_o(unused_rx_done),
        .parity_err_o(unused_parity_err)
    );
endmodule

`default_nettype wire
