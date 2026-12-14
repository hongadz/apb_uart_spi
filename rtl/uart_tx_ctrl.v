// -----------------------------------------------------------------------------
// uart_tx_ctrl — controller của bộ phát (FSMD)
//   IDLE → WAIT → START → DATA → [PAR] → STOP1 → [STOP2] → IDLE
//   Nhận cờ từ datapath, phát lệnh dp_* (Mealy, rộng 1 chu kỳ).
// -----------------------------------------------------------------------------
module uart_tx_ctrl (
    input  wire clk,
    input  wire rst_n,
    input  wire srst,
    input  wire start,          // xung 1 chu kỳ, chỉ đến khi tx_done = 1
    input  wire tick,
    input  wire cts_s,          // cts_n đã đồng bộ
    input  wire bit_end,        // tick cuối của bit hiện tại
    input  wire last_bit,       // đang ở bit dữ liệu cuối
    input  wire parity_en,
    input  wire stop_bits,      // 0: 1 stop, 1: 2 stop
    output wire dp_srst,
    output wire dp_load,
    output wire dp_start,
    output wire dp_first,
    output wire dp_next,
    output wire dp_par,
    output wire dp_stop,
    output wire dp_done
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_WAIT  = 3'd1,
                     S_START = 3'd2,
                     S_DATA  = 3'd3,
                     S_PAR   = 3'd4,
                     S_STOP1 = 3'd5,
                     S_STOP2 = 3'd6;

    (* fsm_encoding = "none" *) reg [2:0] state;   // mã nhị phân 3 bit, không để Yosys đổi sang one-hot
    reg [2:0] state_nx;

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
        if (srst) begin
            state_nx = S_IDLE;
        end else begin
            case (state)
                S_IDLE: begin
                    if (start) begin
                        state_nx = S_WAIT;
                    end else begin
                        state_nx = S_IDLE;
                    end
                end
                S_WAIT: begin
                    // cts_n chỉ xét trước start bit
                    if (tick && !cts_s) begin
                        state_nx = S_START;
                    end else begin
                        state_nx = S_WAIT;
                    end
                end
                S_START: begin
                    if (bit_end) begin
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
                    if (bit_end) begin
                        if (stop_bits) begin
                            state_nx = S_STOP2;
                        end else begin
                            state_nx = S_IDLE;
                        end
                    end else begin
                        state_nx = S_STOP1;
                    end
                end
                S_STOP2: begin
                    if (bit_end) begin
                        state_nx = S_IDLE;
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
    wire run = ~srst;

    assign dp_srst  = srst;
    assign dp_load  = run & (state == S_IDLE)  & start;
    assign dp_start = run & (state == S_WAIT)  & tick & ~cts_s;
    assign dp_first = run & (state == S_START) & bit_end;
    assign dp_next  = run & (state == S_DATA)  & bit_end & ~last_bit;
    assign dp_par   = run & (state == S_DATA)  & bit_end &  last_bit &  parity_en;
    assign dp_stop  = run & (((state == S_DATA) & bit_end & last_bit & ~parity_en)
                           | ((state == S_PAR)  & bit_end));
    assign dp_done  = run & bit_end & (((state == S_STOP1) & ~stop_bits) | (state == S_STOP2));
endmodule

