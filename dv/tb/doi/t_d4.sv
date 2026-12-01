// ===== G4: bộ thu — 24 dạng khung × 7 tốc độ × δ ±2,0 %, nhiễu, cờ lỗi, rx_dis (spec 6.2) =====

// D4.01–D4.07 — spec 6.2: ở tốc độ chỉ số bi, bên ngoài phát 24 dạng khung với δ = −2,0 %, 0, +2,0 %, mỗi dạng một chùm
//   khung liền nhau (không nghỉ); CPU đọc từng khung.
// Tiêu chí đạt: RXDATA đúng, không cờ lỗi, không overrun ở mọi khung.
task automatic t_d4_sweep(int bi);
  real deltas [3] = '{-0.02, 0.0, 0.02};
  int per_cfg = (bi < 3) ? 2 : 3;
  real b = bit_ns(BAUD_RATE[bi]);
  set_watchdog(3.0 * 24.0 * real'(per_cfg + 1) * 12.0 * b * 2.0 + 2_000_000.0);
  tb_start();
  foreach (deltas[i]) rx_sweep(bi, deltas[i], per_cfg, $sformatf("D4 %0d baud δ=%.1f%%", BAUD_RATE[bi], 100.0 * deltas[i]));
  check(sb.pending() == 0, $sformatf("scoreboard còn %0d khung chưa đọc", sb.pending()));
endtask

// D4.08 — spec 4.5, 6.2: thời điểm rx_done và rx_busy (SI-08) cho 24 dạng khung ở 115 200 baud, 2 dạng ở 9 600 và 2 400.
// Tiêu chí đạt: rx_done trong [t_fall + (N − 9/16)b + T, t_fall + (N − 1/2)b + 8T]; rx_busy = 1 ở lần đọc trước.
task automatic t_d4_08();
  set_watchdog(60_000_000.0);
  tb_start();
  for (int i = 0; i < 24; i++)
    rx_done_timing(cfg_of_index(i), BAUD_I115200, 8'($urandom), $sformatf("D4.08 %s 115200", cfg_str(cfg_of_index(i))));
  rx_done_timing(cfg_of_index(0),  BAUD_I9600,  8'h96, "D4.08 5N1 9600");
  rx_done_timing(cfg_of_index(23), BAUD_I9600,  8'h69, "D4.08 8E2 9600");
  rx_done_timing(cfg_of_index(5),  BAUD_I2400,  8'h0F, "D4.08 5E2 2400");
endtask

// D4.09 — spec 6.2: xung thấp 0,05; 0,20; 0,30; 0,39 bit trên đường nghỉ ở 2 400, 9 600, 115 200 baud không tạo khung;
//   xung ngắn đặt xa điểm giữa bit trong start, dữ liệu, stop bit không làm sai khung.
// Tiêu chí đạt: STAT = 0x1 sau mỗi xung; khung sau xung và khung có xung giữa bit đều đúng.
task automatic t_d4_09();
  int bis [3] = '{BAUD_I2400, BAUD_I9600, BAUD_I115200};
  real ws [4] = '{0.05, 0.20, 0.30, 0.39};
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  logic [31:0] s, r;
  set_watchdog(200_000_000.0);
  tb_start();
  foreach (bis[i]) begin
    real b = bit_ns(BAUD_RATE[bis[i]]);
    real fr = real'(frame_bits(c)) * b;
    uart_setup(c, bis[i]);
    foreach (ws[k]) begin
      utx.glitch(ws[k] * b);
      #(fr);
      rd_chk(ADDR_STAT, 32'h1, $sformatf("STAT sau xung %.2f bit ở %0d baud", ws[k], BAUD_RATE[bis[i]]));
    end
    rx_and_check(8'($urandom), c, b, $sformatf("D4.09 khung sau xung ở %0d baud", BAUD_RATE[bis[i]]));
    // xung 0,15 bit ở đầu bit k (k = 0 start, 1..8 dữ liệu, 9 parity, 10 stop)
    for (int k = 0; k < 11; k++) begin
      logic [7:0] d = 8'($urandom);
      sb.expect_frame(d, 1'b0, 1'b0, 1'b0, $sformatf("D4.09 xung ở bit %0d, %0d baud", k, BAUD_RATE[bis[i]]));
      send_spike(d, c, b, k, 0.05, 0.15);
      wait_rx_done(fr, $sformatf("D4.09 xung ở bit %0d", k), s);
      rd(ADDR_RXDATA, r);
      sb.check_rx(r, s);
      #(b);
    end
  end
endtask

// D4.10 — spec 6.2: cờ lỗi ở 24 dạng khung (57 600 baud): khung đúng; sai parity; stop bit 1 = 0; stop bit 2 = 0; sai
//   parity và stop 1 = 0 cùng lúc. Đọc RXDATA xoá cờ.
// Tiêu chí đạt: RXDATA, parity_err, frame_err đúng; cờ bằng 0 sau khi đọc RXDATA.
task automatic t_d4_10();
  int bi = 5;
  real b = bit_ns(BAUD_RATE[bi]);
  frame_cfg_t c;
  string t;
  set_watchdog(100_000_000.0);
  tb_start();
  for (int i = 0; i < 24; i++) begin
    c = cfg_of_index(i);
    t = $sformatf("D4.10 %s", cfg_str(c));
    uart_setup(c, bi);
    rx_and_check(8'($urandom), c, b, {t, " đúng"});
    if (c.parity_en) rx_and_check(8'($urandom), c, b, {t, " sai parity"}, 1'b1);
    rx_and_check(8'($urandom), c, b, {t, " stop 1 = 0"}, 1'b0, 1'b1);
    #(b);
    if (c.stop_bits) rx_and_check(8'($urandom), c, b, {t, " stop 2 = 0"}, 1'b0, 1'b0, 1'b1);
    #(b);
    if (c.parity_en) rx_and_check(8'($urandom), c, b, {t, " sai parity + stop 1 = 0"}, 1'b1, 1'b1);
    #(b);
    cov.sample_frame(c, bi);
  end
endtask

// D4.11 — spec 4.2, 6.2, 6.4: rx_dis = 1: khung trên rx bị bỏ qua (không rx_busy, rx_done), STAT.rx_dis = 1, rts_n = 1;
//   rx_dis về 0: nhận bình thường; khung nhận xong rồi đặt rx_dis = 1: RXDATA, rx_done giữ nguyên tới khi đọc.
// Tiêu chí đạt: STAT, RXDATA, rts_n đúng ở từng bước.
task automatic t_d4_11();
  frame_cfg_t c  = mk_cfg(8);
  frame_cfg_t cd = mk_cfg(8, 0, 0, 0, 0, 1);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s, r;
  set_watchdog(10_000_000.0);
  tb_start();
  uart_setup(cd, BAUD_I115200);
  #1;
  check(vuart.rts_n === 1'b1, "rts_n = 1 khi rx_dis = 1");
  fork
    utx.send(8'hA5, c, b);
    begin
      #(5.0 * b);
      rd_chk(ADDR_STAT, 32'h21, "STAT giữa khung khi rx_dis = 1");
    end
  join
  #(2.0 * b);
  rd_chk(ADDR_STAT, 32'h21, "STAT sau khung khi rx_dis = 1");
  rd_chk(ADDR_RXDATA, 32'h0, "RXDATA không đổi khi rx_dis = 1");
  uart_setup(c, BAUD_I115200);
  #1;
  check(vuart.rts_n === 1'b0, "rts_n = 0 khi rx_dis = 0");
  rx_and_check(8'h3C, c, b, "D4.11 khung sau khi bật bộ thu");
  utx.send(8'hC3, c, b);
  wait_rx_done(fr, "D4.11 khung trước khi tắt", s);
  wr(ADDR_CFG, cfg_word(cd));
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b1 && s[ST_RX_DIS] === 1'b1, $sformatf("STAT = 0x%02h giữ rx_done khi tắt bộ thu", s[7:0]));
  rd(ADDR_RXDATA, r);
  check_eq(r, 32'hC3, "RXDATA giữ khung đã nhận khi tắt bộ thu");
  rd_chk(ADDR_STAT, 32'h21, "STAT sau đọc RXDATA khi rx_dis = 1");
endtask

// D4.12 — spec 6.2: đường rx giữ 0 trong 3 độ dài khung (break): đúng một khung có frame_err, không overrun, không bắt
//   lại khung khi đường vẫn 0; sau khi đường về 1, khung kế nhận đúng.
// Tiêu chí đạt: rx_done = 1, frame_err = 1, overrun = 0, RXDATA = 0; khung sau đúng.
task automatic t_d4_12();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s, r;
  set_watchdog(10_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  drive_rx(1'b0, 3.0 * fr);
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b1 && s[ST_FRAME_ERR] === 1'b1 && s[ST_OVERRUN] === 1'b0,
        $sformatf("STAT = 0x%02h khi đường giữ 0: cần rx_done, frame_err, không overrun", s[7:0]));
  rd(ADDR_RXDATA, r);
  check_eq(r, 32'h0, "RXDATA = 0 khi đường giữ 0");
  #(fr);
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b0, $sformatf("STAT = 0x%02h: không bắt lại khung khi đường vẫn 0", s[7:0]));
  drive_rx(1'b1, 2.0 * b);
  rd_chk(ADDR_STAT, 32'h1, "STAT sau khi đường về 1");
  rx_and_check(8'h5A, c, b, "D4.12 khung sau break");
endtask
