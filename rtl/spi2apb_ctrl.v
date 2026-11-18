`default_nettype none

// -----------------------------------------------------------------------------
// spi2apb_ctrl — controller của cầu SPI → APB (FSMD), gồm 2 FSM:
//   FSM khung SPI : CMD (bit 0–7) → PAD (8–15) → DATA (16–47) → STAT (48–55)
//                   → DONE (56, bỏ qua SCLK). cs_n = 1 ở bất kỳ đâu → CMD.
//   FSM APB master: IDLE → SETUP → ACCESS (chờ pready) → IDLE.
//                   Không bị cs_n huỷ: giao dịch đã phát chạy hết.
//   Đọc: phát APB sau sườn lên SCLK thứ 8; ghi: sau sườn lên thứ 48.
// -----------------------------------------------------------------------------
module spi2apb_ctrl (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       cs_s,         // cs_n đã đồng bộ
    input  wire       sclk_rise,
    input  wire       sclk_fall,
    input  wire [5:0] bit_cnt,      // số sườn lên đã nhận
    input  wire [5:0] cnt_next,     // bit_cnt + 1
    input  wire       cmd_ok_nx,    // byte lệnh đang chốt có [6:4] = 000
    input  wire       cmd_rd_nx,    // byte lệnh đang chốt là lệnh đọc
    input  wire       cmd_rw,       // byte lệnh đã chốt: 1 = ghi
    input  wire       cmd_err,      // byte lệnh đã chốt có [6:4] != 000
    input  wire       pready,
    output wire       dp_clr,       // cs_n = 1: xoá khung
    output wire       dp_shift_in,  // dịch MOSI vào
    output wire       dp_cmd,       // chốt byte lệnh và paddr
    output wire       req_rd,       // phát giao dịch APB đọc
    output wire       req_wr,       // phát giao dịch APB ghi
    output wire       dp_penable,   // SETUP → ACCESS
    output wire       dp_apb_end,   // ACCESS hoàn tất
    output wire       dp_miso_sh,   // MISO: bit dữ liệu B2–B5
    output wire       dp_miso_ce,   // MISO: cmd_err (bit 54)
    output wire       dp_miso_pe,   // MISO: pslverr (bit 55)
    output wire       dp_miso_0     // MISO: 0
);
    localparam [2:0] F_CMD  = 3'd0,
                     F_PAD  = 3'd1,
                     F_DATA = 3'd2,
                     F_STAT = 3'd3,
                     F_DONE = 3'd4;

    localparam [1:0] A_IDLE   = 2'd0,
                     A_SETUP  = 2'd1,
                     A_ACCESS = 2'd2;

    reg [2:0] fst, fst_nx;
    reg [1:0] ast, ast_nx;

    // ---------------- FSM khung SPI ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fst <= F_CMD;
        end else begin
            fst <= fst_nx;
        end
    end

    always @(*) begin
        if (cs_s) begin
            fst_nx = F_CMD;
        end else if (sclk_rise) begin
            case (fst)
                F_CMD: begin
                    if (cnt_next == 6'd8) begin
                        fst_nx = F_PAD;
                    end else begin
                        fst_nx = F_CMD;
                    end
                end
                F_PAD: begin
                    if (cnt_next == 6'd16) begin
                        fst_nx = F_DATA;
                    end else begin
                        fst_nx = F_PAD;
                    end
                end
                F_DATA: begin
                    if (cnt_next == 6'd48) begin
                        fst_nx = F_STAT;
                    end else begin
                        fst_nx = F_DATA;
                    end
                end
                F_STAT: begin
                    if (cnt_next == 6'd56) begin
                        fst_nx = F_DONE;
                    end else begin
                        fst_nx = F_STAT;
                    end
                end
                F_DONE: begin
                    fst_nx = F_DONE;
                end
                // coverage off
                default: fst_nx = F_CMD;
                // coverage on
            endcase
        end else begin
            fst_nx = fst;
        end
    end

    // ---------------- lệnh phía SPI ----------------
    wire shift_ok = ~cs_s & sclk_rise & (fst != F_DONE);
    wire fall_ok  = ~cs_s & sclk_fall;

    assign dp_clr      = cs_s;
    assign dp_shift_in = shift_ok;
    assign dp_cmd      = shift_ok & (fst == F_CMD)  & (cnt_next == 6'd8);
    assign req_rd      = dp_cmd & cmd_ok_nx & cmd_rd_nx;
    assign req_wr      = shift_ok & (fst == F_DATA) & (cnt_next == 6'd48) & cmd_rw & ~cmd_err;

    // MISO đổi ở sườn xuống: sau sườn lên thứ k phát bit k của khung
    assign dp_miso_sh  = fall_ok & (fst == F_DATA);
    assign dp_miso_ce  = fall_ok & (fst == F_STAT) & (bit_cnt == 6'd54);
    assign dp_miso_pe  = fall_ok & (fst == F_STAT) & (bit_cnt == 6'd55);
    assign dp_miso_0   = fall_ok & ~(dp_miso_sh | dp_miso_ce | dp_miso_pe);

    // ---------------- FSM APB master ----------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ast <= A_IDLE;
        end else begin
            ast <= ast_nx;
        end
    end

    always @(*) begin
        if (req_rd || req_wr) begin
            ast_nx = A_SETUP;
        end else begin
            case (ast)
                A_IDLE: begin
                    ast_nx = A_IDLE;
                end
                A_SETUP: begin
                    ast_nx = A_ACCESS;
                end
                A_ACCESS: begin
                    if (pready) begin
                        ast_nx = A_IDLE;
                    end else begin
                        ast_nx = A_ACCESS;
                    end
                end
                // coverage off
                default: ast_nx = A_IDLE;
                // coverage on
            endcase
        end
    end

    assign dp_penable = (ast == A_SETUP);
    assign dp_apb_end = (ast == A_ACCESS) & pready;
endmodule

`default_nettype wire
