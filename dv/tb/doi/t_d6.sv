// ===== G6: irq, IER, soft_rst giữa khung (spec 6.5, 7) =====

// D6.01 — spec 7: rx_done_ie: irq = 1 trong ≤ 2 chu kỳ sau khi thấy rx_done = 1, = 0 sau đọc RXDATA; err_ie: irq theo
//   parity_err, frame_err, overrun (khung đúng không gây irq khi chỉ bật err_ie).
// Tiêu chí đạt: irq đúng ở mọi điểm đo.
task automatic t_d6_01();
  frame_cfg_t c = mk_cfg(8, 0, 1, 0);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s, r;
  set_watchdog(20_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  // rx_done_ie
  wr(ADDR_IER, IER_RX_DONE);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 khi chưa có khung (rx_done_ie)");
  utx.send(8'h12, c, b);
  wait_rx_done(fr, "D6.01 rx_done_ie", s);
  wait_cyc(2);
  check(vuart.irq === 1'b1, "irq = 1 khi rx_done = 1 và rx_done_ie = 1");
  cov.sample_irq(2);
  rd(ADDR_RXDATA, r);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 sau đọc RXDATA");
  // err_ie
  wr(ADDR_IER, IER_ERR);
  utx.send(8'h34, c, b);
  wait_rx_done(fr, "D6.01 khung đúng", s);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 với khung đúng khi chỉ bật err_ie");
  rd(ADDR_RXDATA, r);
  utx.send(8'h56, c, b, 1'b1);
  wait_rx_done(fr, "D6.01 sai parity", s);
  wait_cyc(2);
  check(vuart.irq === 1'b1, "irq = 1 khi parity_err (err_ie)");
  cov.sample_irq(3);
  rd(ADDR_RXDATA, r);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 sau đọc RXDATA (parity_err)");
  utx.send(8'h78, c, b, 1'b0, 1'b1);
  wait_rx_done(fr, "D6.01 stop = 0", s);
  wait_cyc(2);
  check(vuart.irq === 1'b1, "irq = 1 khi frame_err (err_ie)");
  #(b);
  rd(ADDR_RXDATA, r);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 sau đọc RXDATA (frame_err)");
  utx.send(8'h9A, c, b);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 sau khung đúng đầu tiên (chưa overrun)");
  utx.send(8'hBC, c, b);
  #(b);
  wait_cyc(2);
  check(vuart.irq === 1'b1, "irq = 1 khi overrun (err_ie)");
  rd(ADDR_RXDATA, r);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "irq = 0 sau đọc RXDATA (overrun)");
endtask

// D6.02 — spec 7: tổ hợp IER: IER = 0 thì irq = 0 dù tx_done = 1, rx_done = 1, có lỗi; mỗi bit IER chỉ cho nguồn của nó.
// Tiêu chí đạt: irq = OR của (IER & nguồn) ở mọi tổ hợp.
task automatic t_d6_02();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s, r;
  set_watchdog(10_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  utx.send(8'h55, c, b, 1'b1);       // rx_done = 1, parity_err = 1; tx_done = 1
  wait_rx_done(fr, "D6.02", s);
  for (int m = 0; m < 8; m++) begin
    wr(ADDR_IER, 32'(m));
    wait_cyc(2);
    check(vuart.irq === (m != 0), $sformatf("IER = %03b, mọi nguồn = 1: irq = %b", m, vuart.irq));
  end
  rd(ADDR_RXDATA, r);
  for (int m = 0; m < 8; m++) begin
    wr(ADDR_IER, 32'(m));
    wait_cyc(2);
    check(vuart.irq === m[0], $sformatf("IER = %03b, chỉ tx_done = 1: irq = %b", m, vuart.irq));
  end
  wr(ADDR_IER, 32'h0);
endtask

// D6.03 — spec 6.5: soft_rst giữa khung TX (9 600 baud, sau 4,5 bit): tx về 1 ngay, tx_done = 1, không còn bit nào của
//   khung; thanh ghi về reset; khung mới sau đó đúng.
// Tiêu chí đạt: tx = 1 trong ≤ 3 chu kỳ; không có sườn xuống trên tx trong 2 khung sau; STAT = 0x1; khung mới đúng.
task automatic t_d6_03();
  frame_cfg_t c = mk_cfg(8, 1, 1, 1);
  real b = bit_ns(BAUD_RATE[BAUD_I9600]);
  real fr = real'(frame_bits(c)) * b;
  int n;
  set_watchdog(30_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I9600);
  tx_char(8'h00);
  @(negedge vuart.tx);
  #(4.5 * b);
  check(vuart.tx === 1'b0, "tx = 0 giữa khung dữ liệu 0x00 trước soft_rst");
  soft_reset();
  #1;
  check(vuart.tx === 1'b1, "tx = 1 ngay sau soft_rst giữa khung");
  count_tx_falls(2.0 * fr, n);
  check(n == 0, $sformatf("không còn bit nào trên tx sau soft_rst (%0d sườn xuống)", n));
  urx.flush();
  rd_chk(ADDR_STAT, STAT_RESET, "STAT sau soft_rst giữa khung TX");
  check_model_regs("sau soft_rst giữa khung TX");
  uart_setup(c, BAUD_I9600);
  tx_and_check(8'hA7, c, b, "D6.03 khung sau soft_rst");
endtask

// D6.04 — spec 6.5: soft_rst giữa khung RX (9 600 baud, sau 4,5 bit; phần còn lại của khung bằng 1): rx_busy = 0 ngay,
//   không rx_done khi khung dở kết thúc; RXDATA, cờ về 0; khung mới sau đó đúng.
// Tiêu chí đạt: STAT = 0x1, RXDATA = 0 sau soft_rst và sau khi khung dở kết thúc; khung mới đúng.
task automatic t_d6_04();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I9600]);
  logic [31:0] s;
  set_watchdog(30_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I9600);
  utx.send(8'h77, c, b);              // khung trước: RXDATA = 0x77, rx_done = 1
  #(b);
  fork
    utx.send(8'hF8, c, b);            // bit 0..2 = 0, bit 3..7 = 1
    begin
      #(4.5 * b);
      rd_stat(s);
      check(s[ST_RX_BUSY] === 1'b1, "rx_busy = 1 trước soft_rst");
      soft_reset();
      rd_chk(ADDR_STAT, STAT_RESET, "STAT ngay sau soft_rst giữa khung RX");
    end
  join
  #(3.0 * b);
  rd_chk(ADDR_STAT, STAT_RESET, "STAT sau khi khung dở kết thúc");
  rd_chk(ADDR_RXDATA, 32'h0, "RXDATA = 0 sau soft_rst");
  uart_setup(c, BAUD_I9600);
  rx_and_check(8'h3E, c, b, "D6.04 khung sau soft_rst");
endtask

// D6.05 — spec 4.4, 6.5: lệnh ghi CTRL có soft_rst và start_tx cùng lúc khi rảnh: không lỗi, không phát khung.
// Tiêu chí đạt: pslverr = 0; không có sườn xuống trên tx; STAT = 0x1.
task automatic t_d6_05();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  int n;
  set_watchdog(5_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  wr(ADDR_TXDATA, 32'hE1);
  wr(ADDR_CTRL, CTRL_SOFT_RST | CTRL_START_TX, 4'hF, 1'b0);
  apb.idle(2);
  rm.reset();
  count_tx_falls(2.0 * fr, n);
  check(n == 0, $sformatf("start_tx bị bỏ qua khi có soft_rst (%0d sườn xuống)", n));
  rd_chk(ADDR_STAT, STAT_RESET, "STAT");
  check_model_regs("D6.05");
endtask
