`timescale 1ns/1ps
// Lockstep ở tần số đổi được (bản của tb_ls_tt.sv dùng để đo Fmax bằng netlist sau P&R + SDF, pd/local/meas.sh):
// tt_um_hust_apb_uart (netlist mới) với tt_um_hust_apb_uart_ref (RTL tham chiếu):
// cùng kích thích ngẫu nhiên trên các chân ui_in/uio_in/rst_n; so uo_out, uio_out,
// uio_oe mỗi chu kỳ (xem dưới). SPI: khung 56 bit hợp lệ, huỷ khung, SCLK nhanh hơn
// đặc tả, sườn SCLK thừa sau bit 56, và đoạn đảo chân hỗn loạn. +SEED +CYCLES.
// Bản đo Fmax: chu kỳ clock = 2 × +HALF ns (mặc định 20); chân vào đổi 1/4 chu kỳ sau sườn lên; so sánh ngay trước
// sườn lên kế tiếp (đầu ra netlist có SDF đã ổn định sau trễ clock→Q và trễ ra chân).
module tb_ls_fmax;
    bit clk = 0;
    real half = 20.0;
    initial begin
        void'($value$plusargs("HALF=%f", half));
        $display("CLOCK period=%.3f ns (%.2f MHz)", 2.0 * half, 1000.0 / (2.0 * half));
        forever #(half) clk = ~clk;
    end

    logic       rst_n = 1'b0;
    logic       cs_n = 1, sclk = 0, mosi = 0, rx_drv = 1, loop = 0, cts_n = 0;
    logic [2:0] ui_hi = 0;
    logic [7:0] uio_in = 0;

    wire [7:0] n_uo, n_uio, n_oe, r_uo, r_uio, r_oe;
    wire       r_tx_d;
    assign #10 r_tx_d = r_uo[0];   // nối vòng: tx tham chiếu trễ 10 ns, không đổi đúng sườn clock
    wire       rx = loop ? r_tx_d : rx_drv;
    wire [7:0] ui_in = {ui_hi, mosi, sclk, cs_n, cts_n, rx};

    tt_um_hust_apb_uart u_new (
        .ui_in(ui_in), .uo_out(n_uo), .uio_in(uio_in), .uio_out(n_uio), .uio_oe(n_oe),
        .ena(1'b1), .clk(clk), .rst_n(rst_n));

    tt_um_hust_apb_uart_ref u_ref (
        .ui_in(ui_in), .uo_out(r_uo), .uio_in(uio_in), .uio_out(r_uio), .uio_oe(r_oe),
        .ena(1'b1), .clk(clk), .rst_n(rst_n));

    wire [23:0] o_new = {n_uo, n_uio, n_oe};
    wire [23:0] o_ref = {r_uo, r_uio, r_oe};
    wire [11:0] cur_div = u_ref.u_uart.u_regs.baud[11:0];

    `include "ls_ops.svh"

    // đổi chân vào ở 1/4 chu kỳ sau sườn lên (xa sườn lên và xa lúc so sánh ở sườn xuống); n = 0 không chờ
    task automatic wait_cyc(input int n);
        if (n > 0) begin
            repeat (n) @(posedge clk);
            #(half / 2.0);
        end
    endtask

    // ---------------- so sánh ----------------
    longint ncyc = 0, nerr = 0, nx = 0;
    longint c_frames = 0, c_abort = 0, c_chaos = 0, c_apb_wr = 0, c_apb_rd = 0, c_slverr = 0;
    longint c_miso1 = 0, c_txfall = 0, c_rxdone = 0, c_rst = 0, c_fast = 0;
    logic   p_tx = 1, p_rxd = 0, p_sel = 0;

    always @(posedge clk) begin
        #(2.0 * half - 0.02);
        ncyc++;
        if (o_new !== o_ref) begin
            nerr++;
            if (nerr <= 10) $display("MISMATCH t=%0t cyc=%0d new=%h ref=%h", $time, ncyc, o_new, o_ref);
        end
        if (rst_n === 1'b1 && $isunknown(o_new)) begin
            nx++;
            if (nx <= 5) $display("X_OUT t=%0t new=%h", $time, o_new);
        end
        if (r_uo[2]) c_miso1++;
        if (p_tx && !r_uo[0]) c_txfall++;
        if (!p_rxd && r_uo[4]) c_rxdone++;
        if (u_ref.psel && u_ref.penable) begin
            if (u_ref.pwrite) c_apb_wr++; else c_apb_rd++;
            if (u_ref.pslverr) c_slverr++;
        end
        p_tx = r_uo[0]; p_rxd = r_uo[4];
    end

    // ---------------- SPI master ----------------
    task automatic spi_frame(input logic [7:0] cmd, input logic [31:0] data, input int h);
        logic [55:0] bits = {cmd, 8'($urandom), data, 8'($urandom)};
        int nbits = 56;
        if ($urandom_range(0, 9) == 0) begin              // huỷ khung ở bit bất kỳ
            nbits = $urandom_range(0, 55);
            c_abort++;
        end else if ($urandom_range(0, 9) == 0) begin     // sườn SCLK thừa sau bit 56
            nbits = 56 + $urandom_range(1, 6);
        end
        cs_n = 0;
        wait_cyc($urandom_range(1, 2 * h + 1));
        for (int i = 0; i < nbits; i++) begin
            mosi = (i < 56) ? bits[55 - i] : 1'($urandom);
            wait_cyc(h + ($urandom_range(0, 3) == 0 ? $urandom_range(0, 2) : 0));
            sclk = 1;
            wait_cyc(h + ($urandom_range(0, 3) == 0 ? $urandom_range(0, 2) : 0));
            sclk = 0;
        end
        wait_cyc($urandom_range(0, 2 * h));
        cs_n = 1;
        c_frames++;
    endtask

    initial begin : spi_drv
        bit wr; logic [11:0] a; logic [3:0] s; logic [31:0] d;
        logic [7:0] cmd;
        int h;
        wait (rst_n === 1'b1);
        forever begin
            if ($urandom_range(0, 9) < 8) wait_cyc($urandom_range(0, 30));
            else                          wait_cyc($urandom_range(100, 12 * 16 * (cur_div + 1)));
            if ($urandom_range(0, 49) == 0) begin           // đảo chân hỗn loạn
                c_chaos++;
                repeat ($urandom_range(10, 200)) begin
                    cs_n = ($urandom_range(0, 3) == 0); sclk = $urandom; mosi = $urandom;
                    wait_cyc($urandom_range(1, 20));
                end
                cs_n = 1; sclk = 0;
                continue;
            end
            gen_op(wr, a, s, d);
            cmd = {wr, 3'b000, a[5:2]};
            if ($urandom_range(0, 19) == 0) cmd[6:4] = $urandom;   // lệnh lỗi
            if ($urandom_range(0, 4) == 0) begin h = $urandom_range(1, 4); c_fast++; end
            else                            h = $urandom_range(5, 12);
            spi_frame(cmd, d, h);
        end
    end

    // ---------------- rx ----------------
    task automatic rx_bit(input logic v, input int bt);
        rx_drv = v;
        wait_cyc((bt * $urandom_range(90, 110)) / 100 + 1);
    endtask

    task automatic rx_frame();
        int bt = 16 * cur_div + int'($urandom_range(0, 15));
        int nb = 5 + $urandom_range(0, 3);
        logic [7:0] d = $urandom;
        rx_bit(1'b0, bt);
        if ($urandom_range(0, 19) == 0) begin
            rx_bit(1'b1, bt);
            return;
        end
        for (int i = 0; i < nb; i++) rx_bit(d[i], bt);
        if ($urandom_range(0, 1)) rx_bit($urandom, bt);
        repeat ($urandom_range(1, 2)) rx_bit(($urandom_range(0, 9) == 0) ? 1'b0 : 1'b1, bt);
        rx_bit(1'b1, $urandom_range(0, 3 * bt));
    endtask

    initial begin : rx_gen
        forever begin
            automatic int m = $urandom_range(0, 99);
            if (m < 45) begin
                repeat ($urandom_range(1, 8)) rx_frame();
            end else if (m < 65) begin
                loop = 1; wait_cyc($urandom_range(1000, 60000)); loop = 0;
            end else if (m < 85) begin
                repeat ($urandom_range(5, 100)) rx_bit($urandom, $urandom_range(1, 40 * (cur_div + 1)));
            end else begin
                rx_drv = 1; wait_cyc($urandom_range(10, 20000));
            end
        end
    end

    initial begin : misc_gen
        forever begin
            cts_n  = ($urandom_range(0, 9) < 2);
            ui_hi  = $urandom;
            uio_in = $urandom;
            wait_cyc($urandom_range(1, 30000));
        end
    end

    initial begin : rst_gen
        rst_n = 0;
        repeat (3) @(posedge clk);
        #(half / 2.0) rst_n = 1;
        forever begin
            wait_cyc($urandom_range(50000, 400000));
            #(0.15 * half) rst_n = 0; c_rst++;
            wait_cyc($urandom_range(1, 4));
            #(0.1 * half) rst_n = 1;
        end
    end

    initial begin
        int unsigned seed;
        longint cycles;
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        if (!$value$plusargs("CYCLES=%d", cycles)) cycles = 2000000;
        wait (ncyc >= cycles);
        $display("SUMMARY tt seed=%0d cycles=%0d mismatches=%0d x_out=%0d | spi_frames=%0d aborted=%0d fast_sclk=%0d chaos=%0d apb_wr=%0d apb_rd=%0d pslverr=%0d miso1_cyc=%0d tx_frames=%0d rx_done=%0d resets=%0d",
                 seed, ncyc, nerr, nx, c_frames, c_abort, c_fast, c_chaos, c_apb_wr, c_apb_rd, c_slverr, c_miso1, c_txfall, c_rxdone, c_rst);
        if (nerr == 0 && nx == 0) $display("LOCKSTEP_PASS");
        else                      $display("LOCKSTEP_FAIL");
        $finish;
    end
endmodule
