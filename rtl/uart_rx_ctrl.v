// -----------------------------------------------------------------------------
// uart_rx_ctrl — controller của bộ thu (FSMD)
//   IDLE: nhìn rx tại mỗi tick; thấy 0 sau khi đã thấy 1 (armed) → START.
//   START: kiểm tra lại ở giữa start bit (tick 8); rx = 1 là start giả → IDLE.
//   DATA, PAR: lấy mẫu giữa bit, sang bit kế ở tick cuối.
//   STOP1, STOP2: lấy mẫu mọi stop bit; stop bit thứ nhất của khung 2 stop
//   đếm đủ 16 tick; lấy mẫu xong stop bit cuối thì báo ký tự và về IDLE ngay
//   (không đếm nửa sau của stop bit cuối, đặc tả 1.1 mục 6.2).
// -----------------------------------------------------------------------------
module uart_rx_ctrl (
    input  wire clk,
    input  wire rst_n,
    input  wire srst,
    input  wire rx_en,          // = ~rx_dis
    input  wire tick,
    input  wire rx_s,           // rx đã đồng bộ
    input  wire armed,          // đã thấy rx = 1 ở IDLE
    input  wire samp,           // tick lấy mẫu giữa bit
    input  wire bit_end,        // tick cuối của bit
    input  wire last_bit,       // đang ở bit dữ liệu cuối
    input  wire parity_en,
    input  wire stop_bits,      // 0: 1 stop, 1: 2 stop
    output wire dp_srst,
    output wire dp_abort,
    output wire dp_arm,
    output wire dp_cnt_clr,
    output wire dp_accept,
    output wire dp_bit_clr,
    output wire dp_sample_data,
    output wire dp_next_bit,
    output wire dp_sample_par,
    output wire dp_sample_stop,
    output wire dp_done
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_START = 3'd1,
                     S_DATA  = 3'd2,
                     S_PAR   = 3'd3,
                     S_STOP1 = 3'd4,
                     S_STOP2 = 3'd5;

    (* fsm_encoding = "none" *) reg [2:0] state;   // mã nhị phân 3 bit, không để Yosys đổi sang one-hot
    reg [2:0] state_nx;

    wire run = ~srst & rx_en;

    // ---- thanh ghi trạng thái ----
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
        end else begin
            state <= state_nx;
        end
    end

    // ---- trạng thái kế ----
    always @(*) begin
        if (!run) begin
            state_nx = S_IDLE;
        end else begin
            case (state)
                S_IDLE: begin
                    if (tick && !rx_s && armed) begin
                        state_nx = S_START;
                    end else begin
                        state_nx = S_IDLE;
                    end
                end
                S_START: begin
                    if (samp && rx_s) begin
                        state_nx = S_IDLE;          // start giả (xung ngắn)
                    end else if (bit_end) begin
                        state_nx = S_DATA;
                    end else begin
                        state_nx = S_START;
                    end
                end
                S_DATA: begin
                    if (bit_end && last_bit) begin
                        if (parity_en) begin
                            state_nx = S_PAR;
                        end else begin
                            state_nx = S_STOP1;
                        end
                    end else begin
                        state_nx = S_DATA;
                    end
                end
                S_PAR: begin
                    if (bit_end) begin
                        state_nx = S_STOP1;
                    end else begin
                        state_nx = S_PAR;
                    end
                end
                S_STOP1: begin
                    if (samp && !stop_bits) begin
                        state_nx = S_IDLE;          // stop bit cuối: về IDLE ở giữa bit
                    end else if (bit_end) begin
                        state_nx = S_STOP2;         // khung 2 stop: stop 1 đếm đủ 16 tick
                    end else begin
                        state_nx = S_STOP1;
                    end
                end
                S_STOP2: begin
                    if (samp) begin
                        state_nx = S_IDLE;          // stop bit cuối
                    end else begin
                        state_nx = S_STOP2;
                    end
                end
                // coverage off
                default: state_nx = S_IDLE;
                // coverage on
            endcase
        end
    end

    // ---- lệnh cho datapath ----
    assign dp_srst        = srst;
    assign dp_abort       = ~srst & ~rx_en;
    // armed bật ở mọi chu kỳ pclk khi đường nghỉ = 1, không chờ tick: ghi BAUD xoá baud_gen nên tick đầu
    // tiên tới sau div_int chu kỳ, khung phát ngay sau uart_setup vẫn phải được nhận.
    assign dp_arm         = run & (state == S_IDLE)  &  rx_s;
    assign dp_cnt_clr     = run & (state == S_IDLE)  & tick & ~rx_s & armed;
    assign dp_accept      = run & (state == S_START) & samp & ~rx_s;
    assign dp_bit_clr     = run & (state == S_START) & bit_end;
    assign dp_sample_data = run & (state == S_DATA)  & samp;
    assign dp_next_bit    = run & (state == S_DATA)  & bit_end & ~last_bit;
    assign dp_sample_par  = run & (state == S_PAR)   & samp;
    assign dp_sample_stop = run & ((state == S_STOP1) | (state == S_STOP2)) & samp;
    assign dp_done        = run & samp & (((state == S_STOP1) & ~stop_bits) | (state == S_STOP2));
endmodule

