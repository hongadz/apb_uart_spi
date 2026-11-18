// =============================================================================
// abp_uart_spi.v — APB-UART theo đặc tả 1.1 (ET4030) + cầu SPI→APB + wrapper TT
//
// Các module trong file:
//   uart_sync2          : đồng bộ 2 flip-flop cho đầu vào không đồng bộ
//   uart_baud_gen       : bộ chia phân số D = div_int + div_frac/16, phát xung tick (16 tick/bit)
//   uart_tx             : bộ phát, FSM IDLE→WAIT_CTS→START→DATA→PARITY→STOP
//   uart_rx             : bộ thu, lấy mẫu giữa bit (tick 8), kiểm tra mọi stop bit
//   apb_uart_core       : giao tiếp APB4, thanh ghi, pslverr E1–E5, irq, soft reset
//   apb_uart            : module chấm điểm, ĐÚNG tên và cổng theo đặc tả mục 2
//   spi2apb             : SPI mode 0 slave, khung 56 bit → một giao dịch APB
//   tt_um_hust_apb_uart : wrapper Tiny Tapeout
//
// Quy ước: một net clock pclk; mọi khối con dùng xung cho phép tick; không có
// clock sinh bằng logic; reset presetn không đồng bộ, soft reset đồng bộ.
//
// Cách hiểu đặc tả ở các điểm chưa rõ:
//   - rts_n = 1 trong reset, sau đó rts_n = rx_dis | rx_done (thanh ghi, trễ 1 chu kỳ).
//   - Ghi CTRL có soft_rst = 1 không bao giờ báo pslverr (bỏ qua E3), start_tx bị bỏ.
//   - E3 cho TXDATA: mọi lệnh ghi TXDATA khi tx_done = 0, bất kể pstrb.
//   - soft_rst đưa MỌI thanh ghi (kể cả TXDATA, RXDATA, cờ STAT) về giá trị reset.
//   - start_tx khi CFG.tx_dis = 1: bị bỏ qua, tx_done giữ 1.
//   - Đọc RXDATA cùng chu kỳ với ký tự mới hoàn tất: ký tự mới được nhận, không overrun.
//
// Lint: verilator --lint-only -Wall --top-module apb_uart abp_uart_spi.v
//       (hoặc --top-module tt_um_hust_apb_uart)
// =============================================================================
`default_nettype none
/* verilator lint_off DECLFILENAME */

// -----------------------------------------------------------------------------
// Đồng bộ 2 flip-flop
// -----------------------------------------------------------------------------
module uart_sync2 #(
    parameter [0:0] RST_VAL = 1'b1
) (
    input  wire clk,
    input  wire rst_n,
    input  wire d,
    output wire q
);
    reg s1, s2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1 <= RST_VAL;
            s2 <= RST_VAL;
        end else begin
            s1 <= d;
            s2 <= s1;
        end
    end
    assign q = s2;
endmodule

// -----------------------------------------------------------------------------
// Bộ sinh baud phân số
//   Mỗi chu kỳ tick dài L = div_int + carry chu kỳ pclk,
//   carry = 1 khi acc + div_frac >= 16; tại mỗi tick acc <= (acc + div_frac) mod 16.
//   16 tick liên tiếp dài đúng 16*div_int + div_frac = 16*D chu kỳ pclk.
// -----------------------------------------------------------------------------
module uart_baud_gen (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clr,        // xoá bộ đếm (soft reset, ghi BAUD)
    input  wire [11:0] div_int,
    input  wire [3:0]  div_frac,
    output reg         tick
);
    reg  [11:0] cnt;
    reg  [3:0]  acc;
    wire [4:0]  sum  = {1'b0, acc} + {1'b0, div_frac};
    wire [12:0] last = {1'b0, div_int} + {12'd0, sum[4]} - 13'd1;   // L - 1
    wire        hit  = ({1'b0, cnt} >= last);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt  <= 12'd0;
            acc  <= 4'd0;
            tick <= 1'b0;
        end else if (clr) begin
            cnt  <= 12'd0;
            acc  <= 4'd0;
            tick <= 1'b0;
        end else if (hit) begin
            cnt  <= 12'd0;
            acc  <= sum[3:0];
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 12'd1;
            tick <= 1'b0;
        end
    end
endmodule

// -----------------------------------------------------------------------------
// Bộ phát UART
// -----------------------------------------------------------------------------
module uart_tx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       srst,
    input  wire       tick,
    input  wire       start,        // xung 1 chu kỳ, chỉ đến khi tx_done = 1
    input  wire       cts_s,        // cts_n đã đồng bộ
    input  wire [7:0] data,
    input  wire [1:0] data_bits,    // 00:5 … 11:8
    input  wire       stop_bits,    // 0:1 stop, 1:2 stop
    input  wire       parity_en,
    input  wire       parity_type,  // 1: chẵn, 0: lẻ
    output reg        tx,
    output reg        tx_done
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_WAIT  = 3'd1,
                     S_START = 3'd2,
                     S_DATA  = 3'd3,
                     S_PAR   = 3'd4,
                     S_STOP  = 3'd5;

    reg [2:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_cnt;
    reg       stop_cnt;
    reg [7:0] shreg;
    reg       par;          // XOR các bit dữ liệu

    reg [7:0] mask;
    always @(*) begin
        case (data_bits)
            2'b00:   mask = 8'h1F;
            2'b01:   mask = 8'h3F;
            2'b10:   mask = 8'h7F;
            default: mask = 8'hFF;
        endcase
    end
    wire [7:0] dm       = data & mask;
    wire [2:0] last_bit = {1'b0, data_bits} + 3'd4;   // N - 1
    wire       bit_end  = tick && (tick_cnt == 4'd15);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            shreg    <= 8'd0;
            par      <= 1'b0;
            tx       <= 1'b1;
            tx_done  <= 1'b1;
        end else if (srst) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            shreg    <= 8'd0;
            par      <= 1'b0;
            tx       <= 1'b1;
            tx_done  <= 1'b1;
        end else begin
            if (tick) tick_cnt <= tick_cnt + 4'd1;
            case (state)
                S_IDLE: begin
                    tx <= 1'b1;
                    if (start) begin
                        shreg   <= dm;
                        par     <= ^dm;
                        tx_done <= 1'b0;
                        state   <= S_WAIT;
                    end
                end
                S_WAIT: begin
                    // cts_n chỉ xét trước start bit
                    if (tick && !cts_s) begin
                        tx       <= 1'b0;
                        tick_cnt <= 4'd0;
                        state    <= S_START;
                    end
                end
                S_START: begin
                    if (bit_end) begin
                        tx      <= shreg[0];
                        bit_cnt <= 3'd0;
                        state   <= S_DATA;
                    end
                end
                S_DATA: begin
                    if (bit_end) begin
                        if (bit_cnt == last_bit) begin
                            if (parity_en) begin
                                tx    <= par ^ ~parity_type;
                                state <= S_PAR;
                            end else begin
                                tx       <= 1'b1;
                                stop_cnt <= 1'b0;
                                state    <= S_STOP;
                            end
                        end else begin
                            tx      <= shreg[1];
                            shreg   <= {1'b0, shreg[7:1]};
                            bit_cnt <= bit_cnt + 3'd1;
                        end
                    end
                end
                S_PAR: begin
                    if (bit_end) begin
                        tx       <= 1'b1;
                        stop_cnt <= 1'b0;
                        state    <= S_STOP;
                    end
                end
                S_STOP: begin
                    if (bit_end) begin
                        if (stop_cnt == stop_bits) begin
                            tx_done <= 1'b1;
                            state   <= S_IDLE;
                        end else begin
                            stop_cnt <= 1'b1;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

// -----------------------------------------------------------------------------
// Bộ thu UART
//   IDLE: nhìn rx tại mỗi tick; thấy 0 sau khi đã thấy 1 → START (tick_cnt = 0).
//   Lấy mẫu khi tick_cnt chuyển 7→8 (tick 8 = giữa bit), sang bit khi 15→0.
//   Lấy mẫu stop bit cuối xong → rx_valid, về IDLE ngay (bỏ nửa sau stop cuối).
// -----------------------------------------------------------------------------
module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       srst,
    input  wire       tick,
    input  wire       rx_s,         // rx đã đồng bộ
    input  wire       rx_en,        // = ~rx_dis
    input  wire [1:0] data_bits,
    input  wire       stop_bits,
    input  wire       parity_en,
    input  wire       parity_type,
    output reg  [7:0] data,         // rx_data[7:N] = 0
    output reg        rx_valid,     // xung 1 chu kỳ khi khung xong
    output reg        perr,         // có hiệu lực khi rx_valid = 1
    output reg        ferr,
    output reg        busy
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_START = 3'd1,
                     S_DATA  = 3'd2,
                     S_PAR   = 3'd3,
                     S_STOP  = 3'd4;

    reg [2:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_cnt;
    reg       stop_cnt;
    reg       par_acc;
    reg       armed;        // đã thấy rx = 1 ở IDLE (chống bắt lại khi đường dây giữ 0)

    wire [2:0] last_bit = {1'b0, data_bits} + 3'd4;
    wire       samp     = tick && (tick_cnt == 4'd7);
    wire       bit_end  = tick && (tick_cnt == 4'd15);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            par_acc  <= 1'b0;
            armed    <= 1'b0;
            data     <= 8'd0;
            rx_valid <= 1'b0;
            perr     <= 1'b0;
            ferr     <= 1'b0;
            busy     <= 1'b0;
        end else if (srst || !rx_en) begin
            state    <= S_IDLE;
            tick_cnt <= 4'd0;
            bit_cnt  <= 3'd0;
            stop_cnt <= 1'b0;
            par_acc  <= 1'b0;
            armed    <= 1'b0;
            rx_valid <= 1'b0;
            busy     <= 1'b0;
            if (srst) begin
                data <= 8'd0;
                perr <= 1'b0;
                ferr <= 1'b0;
            end
        end else begin
            rx_valid <= 1'b0;
            if (tick) tick_cnt <= tick_cnt + 4'd1;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (tick) begin
                        if (rx_s) begin
                            armed <= 1'b1;
                        end else if (armed) begin
                            tick_cnt <= 4'd0;
                            state    <= S_START;
                        end
                    end
                end
                S_START: begin
                    if (samp) begin
                        if (rx_s) begin
                            state <= S_IDLE;            // start giả (xung ngắn)
                        end else begin
                            busy    <= 1'b1;            // start hợp lệ
                            data    <= 8'd0;
                            par_acc <= 1'b0;
                            perr    <= 1'b0;
                            ferr    <= 1'b0;
                        end
                    end
                    if (bit_end) begin
                        bit_cnt <= 3'd0;
                        state   <= S_DATA;
                    end
                end
                S_DATA: begin
                    if (samp) begin
                        data[bit_cnt] <= rx_s;
                        par_acc       <= par_acc ^ rx_s;
                    end
                    if (bit_end) begin
                        if (bit_cnt == last_bit) begin
                            stop_cnt <= 1'b0;
                            state    <= parity_en ? S_PAR : S_STOP;
                        end else begin
                            bit_cnt <= bit_cnt + 3'd1;
                        end
                    end
                end
                S_PAR: begin
                    // chẵn: XOR(dữ liệu, parity) phải = 0; lẻ: phải = 1
                    if (samp) perr <= par_acc ^ rx_s ^ ~parity_type;
                    if (bit_end) begin
                        stop_cnt <= 1'b0;
                        state    <= S_STOP;
                    end
                end
                S_STOP: begin
                    if (samp) begin
                        if (!rx_s) ferr <= 1'b1;
                        if (stop_cnt == stop_bits) begin
                            rx_valid <= 1'b1;
                            busy     <= 1'b0;
                            armed    <= rx_s;
                            state    <= S_IDLE;
                        end
                    end
                    if (bit_end) stop_cnt <= 1'b1;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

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

    spi2apb u_spi2apb (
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

`default_nettype wire
