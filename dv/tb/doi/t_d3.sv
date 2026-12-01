// ===== G3: bộ phát — 24 dạng khung × 7 tốc độ, độ rộng bit ±1,0 %, cts_n, tx_dis (spec 4.3, 6.1, 6.3) =====

// D3.01–D3.07 — spec 4.3, 6.1: ở tốc độ chỉ số bi (0 = 2 400 … 6 = 115 200), phát 24 dạng khung, mỗi dạng n mẫu (mẫu đầu
//   0x55); UartExtRx kiểm dữ liệu, parity, stop bit, độ rộng bit trung bình lệch ≤ ±1,0 %.
// Tiêu chí đạt: mọi khung đúng.
task automatic t_d3_sweep(int bi);
  real b = bit_ns(BAUD_RATE[bi]);
  int n_pat = (bi < 3) ? 1 : 3;
  set_watchdog(24.0 * real'(n_pat) * 12.0 * b * 4.0 + 2_000_000.0);
  tb_start();
  utx.set_cts_n(1'b0);
  tx_sweep(bi, n_pat, $sformatf("D3 %0d baud", BAUD_RATE[bi]));
  check(urx.pending() == 0, $sformatf("không có khung thừa trên tx (%0d)", urx.pending()));
endtask

// D3.08 — spec 4.5, 6.1: thời điểm tx_done (SI-06) cho 24 dạng khung ở 115 200 baud và 2 dạng ở 9 600 baud.
// Tiêu chí đạt: tx_done = 0 ngay sau start_tx; = 1 trong [t_end − 2T, t_end + 6T].
task automatic t_d3_08();
  logic [7:0] d;
  set_watchdog(60_000_000.0);
  tb_start();
  for (int i = 0; i < 24; i++) begin
    d = 8'($urandom);
    tx_done_timing(cfg_of_index(i), BAUD_I115200, d, $sformatf("D3.08 %s 115200", cfg_str(cfg_of_index(i))));
  end
  tx_done_timing(cfg_of_index(0),  BAUD_I9600, 8'hA5, "D3.08 5N1 9600");
  tx_done_timing(cfg_of_index(23), BAUD_I9600, 8'h5A, "D3.08 8E2 9600");
endtask

// D3.09 — spec 6.3, 4.2: cts_n và tx_dis. (1) tx_dis = 1: start_tx bị bỏ qua, tx_done giữ 1, không khung. (2) cts_n = 1
//   trước start_tx: chờ, tx_done = 0, tx = 1; cts_n = 0: phát. (3) cts_n lên 1 ở 1,5; 5,5; 9,2 bit giữa khung: khung vẫn
//   đủ. (4) cts_n = 1 ngay khi tx_done lên: khung kế chờ.
// Tiêu chí đạt: số khung và dữ liệu đúng ở từng phần.
task automatic t_d3_09();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  real pts [3] = '{1.5, 5.5, 9.2};
  logic [31:0] s;
  rx_frame_t f;
  bit ok;
  int n;
  set_watchdog(20_000_000.0);
  tb_start();
  utx.set_cts_n(1'b0);
  // (1)
  wr(ADDR_CFG, cfg_word(mk_cfg(8, 0, 0, 0, 1)));
  tx_char(8'h55);
  rd_chk(ADDR_STAT, 32'h11, "(1) STAT khi tx_dis = 1 sau start_tx");
  count_tx_falls(2.0 * fr, n);
  check(n == 0, $sformatf("(1) không có khung khi tx_dis = 1 (thấy %0d sườn)", n));
  // (2)
  uart_setup(c, BAUD_I115200);
  utx.set_cts_n(1'b1);
  tx_char(8'h3C);
  count_tx_falls(3.0 * fr, n);
  check(n == 0, "(2) tx = 1 khi cts_n = 1");
  rd_stat(s);
  check(s[ST_TX_DONE] === 1'b0, "(2) tx_done = 0 khi chờ cts_n");
  utx.set_cts_n(1'b0);
  wait_tx_done(3.0 * fr, "(2)");
  get_frame(fr, "(2)", ok, f);
  if (ok) check_frame(f, 8'h3C, c, b, "(2) khung sau cts_n = 0");
  // (3)
  foreach (pts[i]) begin
    logic [7:0] d = 8'($urandom);
    fork
      tx_char(d);
      begin
        @(negedge vuart.tx);
        #(pts[i] * b);
        utx.set_cts_n(1'b1);
      end
    join
    wait_tx_done(3.0 * fr, $sformatf("(3) %.1f bit", pts[i]));
    get_frame(fr, "(3)", ok, f);
    if (ok) check_frame(f, d, c, b, $sformatf("(3) cts_n lên 1 ở %.1f bit", pts[i]));
    utx.set_cts_n(1'b0);
  end
  // (4)
  tx_char(8'h81);
  wait_tx_done(3.0 * fr, "(4) khung 1");
  utx.set_cts_n(1'b1);
  tx_char(8'h18);
  count_tx_falls(2.0 * fr, n);
  check(n == 0, $sformatf("(4) khung 2 chờ khi cts_n = 1 (thấy %0d sườn xuống)", n));
  utx.set_cts_n(1'b0);
  wait_tx_done(3.0 * fr, "(4) khung 2");
  get_frame(fr, "(4) khung 1", ok, f);
  if (ok) check_frame(f, 8'h81, c, b, "(4) khung 1");
  get_frame(fr, "(4) khung 2", ok, f);
  if (ok) check_frame(f, 8'h18, c, b, "(4) khung 2");
endtask

// D3.10 — spec 4.3 (cộng điểm): 24 dạng khung ở 230 400, 460 800, 921 600 baud.
// Tiêu chí đạt: mọi khung đúng, độ rộng bit trong ±1,0 %.
task automatic t_d3_10();
  set_watchdog(20_000_000.0);
  tb_start();
  for (int bi = 7; bi < BAUD_N; bi++) tx_sweep(bi, 2, $sformatf("D3.10 %0d baud", BAUD_RATE[bi]));
endtask
