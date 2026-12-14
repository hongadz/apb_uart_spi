// -----------------------------------------------------------------------------
// spi2apb_ctrl — controller của cầu SPI → APB (FSMD)
//   Pha khung SPI suy ra trực tiếp từ bit_cnt (bão hoà 56), không cần thanh ghi
//   trạng thái riêng:
//     CMD (0–7) → PAD (8–15) → DATA (16–47) → STAT (48–55) → DONE (56)
//   cs_n = 1 ở bất kỳ đâu xoá bit_cnt → CMD.
//   APB master: trạng thái chính là {psel, penable} trong datapath
//     IDLE = 00, SETUP = 10, ACCESS = 11. Không bị cs_n huỷ.
//   Đọc: phát APB sau sườn lên SCLK thứ 8; ghi: sau sườn lên thứ 48.
// -----------------------------------------------------------------------------
module spi2apb_ctrl (
    input  wire       cs_s,         // cs_n đã đồng bộ
    input  wire       sclk_rise,
    input  wire       sclk_fall,
    input  wire [5:0] bit_cnt,      // số sườn lên đã nhận
    input  wire       cmd_ok_nx,    // byte lệnh đang chốt có [6:4] = 000
    input  wire       cmd_rd_nx,    // byte lệnh đang chốt là lệnh đọc
    input  wire       cmd_rw,       // byte lệnh đã chốt: 1 = ghi
    input  wire       cmd_err,      // byte lệnh đã chốt có [6:4] != 000
    input  wire       psel,
    input  wire       penable,
    input  wire       pready,
    output wire       dp_clr,       // cs_n = 1: xoá khung
    output wire       dp_cnt,       // tăng bit_cnt
    output wire       dp_shift,     // dịch MOSI vào thanh ghi dịch (pha CMD, DATA)
    output wire       dp_cmd,       // chốt byte lệnh và paddr, xoá thanh ghi dịch
    output wire       req_rd,       // phát giao dịch APB đọc
    output wire       req_wr,       // phát giao dịch APB ghi
    output wire       dp_penable,   // SETUP → ACCESS
    output wire       dp_apb_end,   // ACCESS hoàn tất
    output wire       dp_miso_sh,   // MISO: bit dữ liệu B2–B5
    output wire       dp_miso_ce,   // MISO: cmd_err (bit 54)
    output wire       dp_miso_pe,   // MISO: pslverr (bit 55)
    output wire       dp_miso_0     // MISO: 0
);
    // ---------------- pha khung từ bit_cnt ----------------
    wire ph_cmd  = (bit_cnt[5:3] == 3'b000);            //  0–7
    wire ph_data = bit_cnt[5] ^ bit_cnt[4];             // 16–47
    wire ph_done = (bit_cnt[5:3] == 3'b111);            // 56
    wire at_7    = (bit_cnt == 6'd7);
    wire at_47   = (bit_cnt == 6'd47);

    // ---------------- lệnh phía SPI ----------------
    wire rise_ok = ~cs_s & sclk_rise & ~ph_done;
    wire fall_ok = ~cs_s & sclk_fall;

    assign dp_clr     = cs_s;
    assign dp_cnt     = rise_ok;
    assign dp_shift   = rise_ok & (ph_cmd | ph_data);
    assign dp_cmd     = rise_ok & at_7;
    assign req_rd     = dp_cmd & cmd_ok_nx & cmd_rd_nx;
    assign req_wr     = rise_ok & at_47 & cmd_rw & ~cmd_err;

    // MISO đổi ở sườn xuống: sau sườn lên thứ k phát bit k của khung
    assign dp_miso_sh = fall_ok & ph_data;
    assign dp_miso_ce = fall_ok & (bit_cnt == 6'd54);
    assign dp_miso_pe = fall_ok & (bit_cnt == 6'd55);
    assign dp_miso_0  = fall_ok & ~(dp_miso_sh | dp_miso_ce | dp_miso_pe);

    // ---------------- APB master ----------------
    assign dp_penable = psel & ~penable;
    assign dp_apb_end = psel &  penable & pready;
endmodule
