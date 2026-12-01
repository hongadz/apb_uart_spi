// ===== G5: overrun, rts_n (spec 6.2, 6.4) =====

// D5.01 — spec 6.2: overrun ở 24 dạng khung (115 200 baud): hai khung liền nhau không đọc → rx_done = overrun = 1, RXDATA
//   giữ khung đầu; ba khung liền nhau cũng giữ khung đầu; đọc RXDATA xoá cờ; khung kế nhận bình thường.
// Tiêu chí đạt: cờ và dữ liệu đúng ở mọi dạng khung.
task automatic t_d5_01();
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  frame_cfg_t c;
  logic [7:0] d0, d1, d2;
  logic [31:0] s, r;
  string t;
  set_watchdog(60_000_000.0);
  tb_start();
  for (int i = 0; i < 24; i++) begin
    c = cfg_of_index(i);
    t = $sformatf("D5.01 %s", cfg_str(c));
    uart_setup(c, BAUD_I115200);
    d0 = 8'($urandom);
    d1 = 8'($urandom);
    d2 = 8'($urandom);
    utx.send(d0, c, b);
    utx.send(d1, c, b);
    if (i % 2 == 1) utx.send(d2, c, b);
    #(b);
    rd_stat(s);
    check(s[ST_RX_DONE] === 1'b1 && s[ST_OVERRUN] === 1'b1 && s[ST_PARITY_ERR] === 1'b0 && s[ST_FRAME_ERR] === 1'b0,
          $sformatf("%s: STAT = 0x%02h, cần rx_done, overrun, không lỗi khác", t, s[7:0]));
    rd(ADDR_RXDATA, r);
    check_eq(r, {24'h0, data_mask(c, d0)}, {t, ": RXDATA giữ khung đầu"});
    rd_stat(s);
    check(s[ST_RX_DONE] === 1'b0 && s[ST_OVERRUN] === 1'b0, $sformatf("%s: STAT = 0x%02h sau đọc RXDATA", t, s[7:0]));
    rx_and_check(8'($urandom), c, b, {t, " khung sau overrun"});
  end
endtask

// D5.02 — spec 6.4: chân rts_n: 0 khi rảnh; 1 từ khi rx_done = 1 tới khi đọc RXDATA; 1 khi rx_dis = 1; trong lúc đang thu
//   (rx_busy = 1, rx_done = 0) vẫn 0. Đo trực tiếp trên chân và qua ap_rts_eq ở mọi lần đọc STAT.
// Tiêu chí đạt: rts_n đúng ở mọi điểm đo.
task automatic t_d5_02();
  frame_cfg_t c = mk_cfg(7, 1, 1, 0);
  real b = bit_ns(BAUD_RATE[BAUD_I9600]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s, r;
  bit ok;

  set_watchdog(30_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I9600);
  #1;
  check(vuart.rts_n === 1'b0, "rts_n = 0 khi rảnh");
  for (int k = 0; k < 4; k++) begin
    // đọc STAT liên tục suốt khung: ap_rts_eq so rts_n với rx_dis | rx_done ở từng lần đọc
    fork
      utx.send(8'($urandom), c, b);
      begin
        wait_stat(ST_RX_BUSY, 1'b1, fr, ok, s);
        check(ok, $sformatf("khung %0d: rx_busy = 1", k));
        wait_stat(ST_RX_DONE, 1'b1, fr, ok, s);
        check(ok, $sformatf("khung %0d: rx_done = 1", k));
      end
    join
    #1;
    check(vuart.rts_n === 1'b1, $sformatf("khung %0d: rts_n = 1 khi rx_done = 1", k));
    #(3.0 * b);
    check(vuart.rts_n === 1'b1, $sformatf("khung %0d: rts_n giữ 1 khi chưa đọc RXDATA", k));
    rd(ADDR_RXDATA, r);
    wait_cyc(1);
    check(vuart.rts_n === 1'b0, $sformatf("khung %0d: rts_n = 0 sau đọc RXDATA", k));
  end
  wr(ADDR_CFG, cfg_word(mk_cfg(7, 1, 1, 0, 0, 1)));
  wait_cyc(1);
  check(vuart.rts_n === 1'b1, "rts_n = 1 khi rx_dis = 1");
  wr(ADDR_CFG, cfg_word(c));
  wait_cyc(1);
  check(vuart.rts_n === 1'b0, "rts_n = 0 khi bật lại bộ thu");
endtask
