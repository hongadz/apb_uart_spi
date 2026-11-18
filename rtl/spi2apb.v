`default_nettype none

// -----------------------------------------------------------------------------
// spi2apb — SPI mode 0 slave, MSB trước, khung 56 bit
//   MOSI: B0 cmd = {rw, 3'b000, paddr[5:2]}, B1 = 0, B2–B5 pwdata, B6 = 0
//   MISO: B0, B1 = 0, B2–B5 prdata (đọc), B6 = {6'b0, cmd_err, pslverr}
//   Đọc: giao dịch APB sau sườn lên SCLK thứ 8; ghi: sau sườn lên thứ 48.
//   cs_n, sclk, mosi qua 2 FF trong miền pclk; f_SCLK <= f_pclk/10.
// -----------------------------------------------------------------------------
module spi2apb (
    input  wire        pclk,
    input  wire        presetn,
    input  wire        spi_cs_n,
    input  wire        spi_sclk,
    input  wire        spi_mosi,
    output reg         spi_miso,
    output reg         psel,
    output reg         penable,
    output reg         pwrite,
    output reg  [11:0] paddr,
    output reg  [3:0]  pstrb,
    output reg  [31:0] pwdata,
    input  wire [31:0] prdata,
    input  wire        pready,
    input  wire        pslverr
);
    wire cs_s, sclk_s, mosi_s;
    uart_sync2 #(.RST_VAL(1'b1)) u_sync_cs   (.clk(pclk), .rst_n(presetn), .d(spi_cs_n), .q(cs_s));
    uart_sync2 #(.RST_VAL(1'b0)) u_sync_sclk (.clk(pclk), .rst_n(presetn), .d(spi_sclk), .q(sclk_s));
    uart_sync2 #(.RST_VAL(1'b0)) u_sync_mosi (.clk(pclk), .rst_n(presetn), .d(spi_mosi), .q(mosi_s));

    localparam [1:0] A_IDLE = 2'd0, A_SETUP = 2'd1, A_ACCESS = 2'd2;

    reg        sclk_d;
    reg [5:0]  bit_cnt;     // số sườn lên đã nhận trong khung, bão hoà ở 56
    reg [31:0] in_sr;
    reg [31:0] out_sr;
    reg        cmd_rw;
    reg        cmd_err;
    reg        err_q;       // pslverr của giao dịch APB trong khung
    reg [1:0]  apb_st;

    wire        sclk_rise = sclk_s & ~sclk_d;
    wire        sclk_fall = ~sclk_s & sclk_d;
    wire [31:0] in_next   = {in_sr[30:0], mosi_s};
    wire [5:0]  cnt_next  = bit_cnt + 6'd1;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            sclk_d   <= 1'b0;
            bit_cnt  <= 6'd0;
            in_sr    <= 32'd0;
            out_sr   <= 32'd0;
            cmd_rw   <= 1'b0;
            cmd_err  <= 1'b0;
            err_q    <= 1'b0;
            spi_miso <= 1'b0;
            apb_st   <= A_IDLE;
            psel     <= 1'b0;
            penable  <= 1'b0;
            pwrite   <= 1'b0;
            paddr    <= 12'd0;
            pstrb    <= 4'd0;
            pwdata   <= 32'd0;
        end else begin
            sclk_d <= sclk_s;

            // ---- APB master: SETUP → ACCESS (chờ pready) ----
            case (apb_st)
                A_SETUP: begin
                    penable <= 1'b1;
                    apb_st  <= A_ACCESS;
                end
                A_ACCESS: begin
                    if (pready) begin
                        psel    <= 1'b0;
                        penable <= 1'b0;
                        err_q   <= pslverr;
                        if (!pwrite) out_sr <= prdata;
                        apb_st  <= A_IDLE;
                    end
                end
                default: apb_st <= A_IDLE;
            endcase

            // ---- SPI slave ----
            if (cs_s) begin
                bit_cnt  <= 6'd0;
                cmd_rw   <= 1'b0;
                cmd_err  <= 1'b0;
                err_q    <= 1'b0;
                out_sr   <= 32'd0;
                spi_miso <= 1'b0;
            end else begin
                if (sclk_rise && (bit_cnt != 6'd56)) begin
                    bit_cnt <= cnt_next;
                    in_sr   <= in_next;
                    if (cnt_next == 6'd8) begin
                        cmd_rw  <= in_next[7];
                        cmd_err <= (in_next[6:4] != 3'b000);
                        paddr   <= {6'd0, in_next[3:0], 2'b00};
                        if ((in_next[6:4] == 3'b000) && !in_next[7]) begin
                            psel    <= 1'b1;       // đọc
                            penable <= 1'b0;
                            pwrite  <= 1'b0;
                            pstrb   <= 4'd0;
                            pwdata  <= 32'd0;
                            apb_st  <= A_SETUP;
                        end
                    end
                    if ((cnt_next == 6'd48) && cmd_rw && !cmd_err) begin
                        psel    <= 1'b1;           // ghi
                        penable <= 1'b0;
                        pwrite  <= 1'b1;
                        pstrb   <= 4'hF;
                        pwdata  <= in_next;
                        apb_st  <= A_SETUP;
                    end
                end
                // MISO đổi ở sườn xuống: sau sườn lên thứ k phát bit k của khung
                if (sclk_fall) begin
                    if ((bit_cnt >= 6'd16) && (bit_cnt < 6'd48)) begin
                        spi_miso <= out_sr[31];
                        out_sr   <= {out_sr[30:0], 1'b0};
                    end else if (bit_cnt == 6'd54) begin
                        spi_miso <= cmd_err;
                    end else if (bit_cnt == 6'd55) begin
                        spi_miso <= err_q;
                    end else begin
                        spi_miso <= 1'b0;
                    end
                end
            end
        end
    end
endmodule

`default_nettype wire
