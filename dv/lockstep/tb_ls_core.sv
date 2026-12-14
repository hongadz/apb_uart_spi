`timescale 1ns/1ps
// Lockstep apb_uart_core (RTL mới) với apb_uart_core_ref (RTL gốc của main):
// cùng kích thích ngẫu nhiên trên APB, rx, cts_n, presetn; so mọi cổng ra ở mỗi
// sườn xuống clock. +SEED=<n> +CYCLES=<n>.
module tb_ls_core;
    bit clk = 0;
    always #5 clk = ~clk;

    logic        rst_n = 1'b0;
    logic        psel = 0, penable = 0, pwrite = 0;
    logic [11:0] paddr = 0;
    logic [3:0]  pstrb = 0;
    logic [31:0] pwdata = 0;
    logic        rx_drv = 1'b1, loop = 1'b0, cts_n = 1'b0;

    wire        n_pready, n_pslverr, n_tx, n_rts_n, n_irq, n_txd, n_rxd, n_pe;
    wire        r_pready, r_pslverr, r_tx, r_rts_n, r_irq, r_txd, r_rxd, r_pe;
    wire [31:0] n_prdata, r_prdata;
    wire        rx = loop ? r_tx : rx_drv;

    apb_uart_core u_new (
        .pclk(clk), .presetn(rst_n), .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
        .pready(n_pready), .pslverr(n_pslverr), .prdata(n_prdata),
        .rx(rx), .cts_n(cts_n), .tx(n_tx), .rts_n(n_rts_n), .irq(n_irq),
        .tx_done_o(n_txd), .rx_done_o(n_rxd), .parity_err_o(n_pe));

    apb_uart_core_ref u_ref (
        .pclk(clk), .presetn(rst_n), .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
        .pready(r_pready), .pslverr(r_pslverr), .prdata(r_prdata),
        .rx(rx), .cts_n(cts_n), .tx(r_tx), .rts_n(r_rts_n), .irq(r_irq),
        .tx_done_o(r_txd), .rx_done_o(r_rxd), .parity_err_o(r_pe));

    wire [39:0] o_new = {n_pready, n_pslverr, n_prdata, n_tx, n_rts_n, n_irq, n_txd, n_rxd, n_pe};
    wire [39:0] o_ref = {r_pready, r_pslverr, r_prdata, r_tx, r_rts_n, r_irq, r_txd, r_rxd, r_pe};
    wire [11:0] cur_div = u_ref.u_regs.baud[11:0];

    `include "ls_ops.svh"

    task automatic wait_cyc(input int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    // ---------------- so sánh ----------------
    longint ncyc = 0, nerr = 0, nx = 0;
    longint c_tick = 0, c_txfall = 0, c_rxdone = 0, c_slverr = 0, c_pe = 0, c_ferr = 0;
    longint c_rst = 0, c_srst = 0, c_ops = 0, c_rdnz = 0;
    logic   p_tx = 1, p_rxd = 0, p_pe = 0, p_fe = 0;

    always @(negedge clk) begin
        ncyc++;
        if (o_new !== o_ref) begin
            nerr++;
            if (nerr <= 10) $display("MISMATCH t=%0t cyc=%0d new=%h ref=%h", $time, ncyc, o_new, o_ref);
        end
        if (rst_n === 1'b1 && $isunknown(o_new)) begin
            nx++;
            if (nx <= 5) $display("X_OUT t=%0t new=%h", $time, o_new);
        end
        if (u_ref.tick) c_tick++;
        if (p_tx && !r_tx) c_txfall++;
        if (!p_rxd && r_rxd) c_rxdone++;
        if (!p_pe && r_pe) c_pe++;
        if (!p_fe && u_ref.u_regs.frame_err) c_ferr++;
        if (r_pslverr) c_slverr++;
        if (u_ref.srst) c_srst++;
        if (psel && penable && !pwrite && r_prdata != 0) c_rdnz++;
        p_tx = r_tx; p_rxd = r_rxd; p_pe = r_pe; p_fe = u_ref.u_regs.frame_err;
    end

    // ---------------- APB ----------------
    task automatic apb(input bit wr, input logic [11:0] a, input logic [3:0] s, input logic [31:0] d);
        @(posedge clk); #1;
        psel = 1; penable = 0; pwrite = wr; paddr = a; pstrb = s; pwdata = d;
        @(posedge clk); #1;
        penable = 1;
        @(posedge clk); #1;
        psel = 0; penable = 0;
        pwrite = $urandom; paddr = $urandom; pstrb = $urandom; pwdata = $urandom;   // rác khi nghỉ
    endtask

    initial begin : apb_drv
        bit wr; logic [11:0] a; logic [3:0] s; logic [31:0] d;
        wait (rst_n === 1'b1);
        forever begin
            if ($urandom_range(0, 9) < 8) wait_cyc($urandom_range(0, 20));
            else                          wait_cyc($urandom_range(100, 12 * 16 * (cur_div + 1)));
            gen_op(wr, a, s, d);
            apb(wr, a, s, d);
            c_ops++;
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
        if ($urandom_range(0, 19) == 0) begin              // xung nhiễu: start ngắn
            rx_bit(1'b1, bt);
            return;
        end
        for (int i = 0; i < nb; i++) rx_bit(d[i], bt);
        if ($urandom_range(0, 1)) rx_bit($urandom, bt);    // bit parity ngẫu nhiên
        repeat ($urandom_range(1, 2)) rx_bit(($urandom_range(0, 9) == 0) ? 1'b0 : 1'b1, bt);
        rx_bit(1'b1, $urandom_range(0, 3 * bt));
    endtask

    initial begin : rx_gen
        forever begin
            automatic int m = $urandom_range(0, 99);
            if (m < 45) begin
                repeat ($urandom_range(1, 8)) rx_frame();
            end else if (m < 65) begin                     // nối vòng tx → rx
                loop = 1; wait_cyc($urandom_range(1000, 60000)); loop = 0;
            end else if (m < 85) begin                     // đảo ngẫu nhiên
                repeat ($urandom_range(5, 100)) rx_bit($urandom, $urandom_range(1, 40 * (cur_div + 1)));
            end else begin
                rx_drv = 1; wait_cyc($urandom_range(10, 20000));
            end
        end
    end

    // ---------------- cts_n ----------------
    initial begin : cts_gen
        forever begin
            cts_n = ($urandom_range(0, 9) < 2);
            wait_cyc($urandom_range(1, 30000));
        end
    end

    // ---------------- presetn ----------------
    initial begin : rst_gen
        rst_n = 0;
        repeat (3) @(posedge clk);
        #2 rst_n = 1;
        forever begin
            wait_cyc($urandom_range(50000, 400000));
            #3 rst_n = 0; c_rst++;
            wait_cyc($urandom_range(1, 4));
            #2 rst_n = 1;
        end
    end

    // ---------------- điều khiển ----------------
    initial begin
        int unsigned seed;
        longint cycles;
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        if (!$value$plusargs("CYCLES=%d", cycles)) cycles = 2000000;
        // hạt giống ngẫu nhiên đặt bằng vsim -sv_seed (seed chỉ để in ra)
        wait (ncyc >= cycles);
        $display("SUMMARY core seed=%0d cycles=%0d mismatches=%0d x_out=%0d | apb_ops=%0d pslverr_cyc=%0d rd_nonzero=%0d ticks=%0d tx_frames=%0d rx_done=%0d parity_err=%0d frame_err=%0d soft_rst=%0d resets=%0d",
                 seed, ncyc, nerr, nx, c_ops, c_slverr, c_rdnz, c_tick, c_txfall, c_rxdone, c_pe, c_ferr, c_srst, c_rst);
        if (nerr == 0 && nx == 0) $display("LOCKSTEP_PASS");
        else                      $display("LOCKSTEP_FAIL");
        $finish;
    end
endmodule
