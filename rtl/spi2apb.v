`default_nettype none

// -----------------------------------------------------------------------------
// spi2apb — SPI mode 0 slave, MSB trước, khung 56 bit
//   MOSI: B0 cmd = {rw, 3'b000, paddr[5:2]}, B1 = 0, B2–B5 pwdata, B6 = 0
//   MISO: B0, B1 = 0, B2–B5 prdata (đọc), B6 = {6'b0, cmd_err, pslverr}
//   Đọc: giao dịch APB sau sườn lên SCLK thứ 8; ghi: sau sườn lên thứ 48.
//   cs_n, sclk, mosi qua sync2 trong miền pclk; f_SCLK <= f_pclk/10.
//   = sync2 ×3 + spi2apb_ctrl (FSM) + spi2apb_dp (datapath)
// -----------------------------------------------------------------------------
module spi2apb (
    input  wire        pclk,
    input  wire        presetn,
    input  wire        spi_cs_n,
    input  wire        spi_sclk,
    input  wire        spi_mosi,
    output wire        spi_miso,
    output wire        psel,
    output wire        penable,
    output wire        pwrite,
    output wire [11:0] paddr,
    output wire [3:0]  pstrb,
    output wire [31:0] pwdata,
    input  wire [31:0] prdata,
    input  wire        pready,
    input  wire        pslverr
);
    // ---------------- đồng bộ đầu vào ----------------
    wire cs_s, sclk_s, mosi_s;
    sync2 #(.RST_VAL(1'b1)) u_sync_cs   (.clk(pclk), .rst_n(presetn), .d(spi_cs_n), .q(cs_s));
    sync2 #(.RST_VAL(1'b0)) u_sync_sclk (.clk(pclk), .rst_n(presetn), .d(spi_sclk), .q(sclk_s));
    sync2 #(.RST_VAL(1'b0)) u_sync_mosi (.clk(pclk), .rst_n(presetn), .d(spi_mosi), .q(mosi_s));

    // ---------------- controller ↔ datapath ----------------
    wire       sclk_rise, sclk_fall, cmd_ok_nx, cmd_rd_nx, cmd_rw, cmd_err, miso_q;
    wire [5:0] bit_cnt, cnt_next;
    wire       dp_clr, dp_shift_in, dp_cmd, req_rd, req_wr, dp_penable, dp_apb_end;
    wire       dp_miso_sh, dp_miso_ce, dp_miso_pe, dp_miso_0;

    spi2apb_ctrl u_ctrl (
        .clk(pclk), .rst_n(presetn), .cs_s(cs_s),
        .sclk_rise(sclk_rise), .sclk_fall(sclk_fall),
        .bit_cnt(bit_cnt), .cnt_next(cnt_next),
        .cmd_ok_nx(cmd_ok_nx), .cmd_rd_nx(cmd_rd_nx), .cmd_rw(cmd_rw), .cmd_err(cmd_err),
        .pready(pready),
        .dp_clr(dp_clr), .dp_shift_in(dp_shift_in), .dp_cmd(dp_cmd),
        .req_rd(req_rd), .req_wr(req_wr), .dp_penable(dp_penable), .dp_apb_end(dp_apb_end),
        .dp_miso_sh(dp_miso_sh), .dp_miso_ce(dp_miso_ce), .dp_miso_pe(dp_miso_pe),
        .dp_miso_0(dp_miso_0)
    );

    spi2apb_dp u_dp (
        .clk(pclk), .rst_n(presetn), .sclk_s(sclk_s), .mosi_s(mosi_s),
        .prdata(prdata), .pslverr(pslverr),
        .dp_clr(dp_clr), .dp_shift_in(dp_shift_in), .dp_cmd(dp_cmd),
        .req_rd(req_rd), .req_wr(req_wr), .dp_penable(dp_penable), .dp_apb_end(dp_apb_end),
        .dp_miso_sh(dp_miso_sh), .dp_miso_ce(dp_miso_ce), .dp_miso_pe(dp_miso_pe),
        .dp_miso_0(dp_miso_0),
        .sclk_rise(sclk_rise), .sclk_fall(sclk_fall),
        .bit_cnt(bit_cnt), .cnt_next(cnt_next),
        .cmd_ok_nx(cmd_ok_nx), .cmd_rd_nx(cmd_rd_nx), .cmd_rw(cmd_rw), .cmd_err(cmd_err),
        .miso_q(miso_q),
        .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata)
    );

    // Đặc tả 1.1 mục 11: MISO = 0 khi spi_cs_n = 1. cs_s trễ 2 chu kỳ do đồng bộ,
    // nên che bằng chân cs_n thô (chỉ là cổng AND ra pad).
    assign spi_miso = miso_q & ~spi_cs_n;
endmodule

`default_nettype wire
