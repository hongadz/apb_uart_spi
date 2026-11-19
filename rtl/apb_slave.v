`default_nettype none

// -----------------------------------------------------------------------------
// apb_slave — giao tiếp APB4 không có wait state (pready = 1)
//   Không có FSM: psel & penable chính là pha ACCESS.
//   Sinh xung ghi/đọc cho uart_regs; pslverr, prdata là tổ hợp trong pha ACCESS.
// -----------------------------------------------------------------------------
module apb_slave (
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [11:0] paddr,
    input  wire [3:0]  pstrb,
    input  wire [31:0] pwdata,
    output wire        pready,
    output wire        pslverr,
    output wire [31:0] prdata,
    // phía thanh ghi
    output wire        wr_en,       // xung ghi ở pha ACCESS
    output wire        rd_en,       // xung đọc ở pha ACCESS
    output wire [11:0] addr,
    output wire [3:0]  strb,
    output wire [31:0] wdata,
    input  wire [31:0] reg_rdata,
    input  wire        reg_err      // E1–E5 của giao dịch hiện tại
);
    assign wr_en   = psel & penable &  pwrite;
    assign rd_en   = psel & penable & ~pwrite;
    assign addr    = paddr;
    assign strb    = pstrb;
    assign wdata   = pwdata;

    assign pready  = 1'b1;
    assign pslverr = (wr_en | rd_en) & reg_err;
    assign prdata  = rd_en ? reg_rdata : 32'd0;
endmodule

`default_nettype wire
