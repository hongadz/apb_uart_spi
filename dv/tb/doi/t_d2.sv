// ===== G2: pslverr E1–E5, thanh ghi không đổi khi lỗi (spec 5.2) =====

// D2.01 — spec 5.2 E1, E2: 12 địa chỉ sai (0x1C, ngoài vùng, không căn word) với đọc và ghi, pstrb 0000, 1111, ngẫu
//   nhiên; ghi RXDATA, STAT với mọi pstrb. Thanh ghi không đổi.
// Tiêu chí đạt: pslverr = 1 ở mọi giao dịch trên; đọc lại 5 thanh ghi khớp mô hình.
task automatic t_d2_01();
  logic [11:0] bad [12] = '{12'h01C, 12'h020, 12'h024, 12'h001, 12'h002, 12'h003, 12'h006, 12'h011,
                             12'h100, 12'h800, 12'hFFC, 12'h11C};
  logic [3:0] strbs [3];
  logic [31:0] d;
  set_watchdog(3_000_000.0);
  tb_start();
  wr(ADDR_TXDATA, 32'h3C);
  wr(ADDR_CFG,    32'h1B);
  wr(ADDR_BAUD,   32'h6051);
  wr(ADDR_IER,    32'h5);
  foreach (bad[i]) begin
    strbs = '{4'h0, 4'hF, 4'($urandom)};
    foreach (strbs[k]) begin
      wr(bad[i], $urandom, strbs[k], 1'b1);
      cov.sample_err(E1);
    end
    rd(bad[i], d, 1'b1);
  end
  for (int s = 0; s < 16; s++) begin
    wr(ADDR_RXDATA, $urandom, 4'(s), 1'b1);
    wr(ADDR_STAT,   $urandom, 4'(s), 1'b1);
    cov.sample_err(E2);
  end
  check_model_regs("D2.01 sau các lệnh lỗi E1, E2");
  rd_chk(ADDR_RXDATA, 32'h0, "RXDATA không đổi");
endtask

// D2.02 — spec 5.2 E3, E4 khi đang phát (2 400 baud): ma trận pstrb của TXDATA (E3 khi pstrb[0] = 1), CTRL start_tx,
//   CFG (E4 khi pstrb[0] = 1), BAUD (E4 khi pstrb[0] hoặc pstrb[1] = 1), IER (không lỗi); soft_rst kèm start_tx không lỗi.
// Tiêu chí đạt: pslverr đúng từng lệnh; thanh ghi không đổi khi lỗi; khung đầu không bị lệnh lỗi làm hỏng.
task automatic t_d2_02();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I2400]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s;
  set_watchdog(6.0 * fr);
  tb_start();
  uart_setup(c, BAUD_I2400);
  tx_char(8'h3C);
  rd_stat(s);
  check(s[ST_TX_DONE] === 1'b0, "tx_done = 0 sau start_tx");
  for (int k = 0; k < 16; k++) begin
    wr(ADDR_TXDATA, 32'h11, 4'(k), k[0]);
    wr(ADDR_CFG,    32'h03, 4'(k), k[0]);
    wr(ADDR_BAUD,   32'h0000_6051, 4'(k), k[0] | k[1]);
    wr(ADDR_IER,    32'h0, 4'(k), 1'b0);
    wr(ADDR_CTRL,   CTRL_START_TX, 4'(k), k[0]);
  end
  check_model_regs("D2.02 trong lúc phát");
  wait_tx_done(2.0 * fr, "D2.02");
  begin
    rx_frame_t f;
    bit ok;
    get_frame(fr, "D2.02", ok, f);
    if (ok) check_frame(f, 8'h3C, c, b, "D2.02 khung đầu");
  end
  // soft_rst cùng start_tx khi đang phát: không lỗi, không có khung mới
  uart_setup(c, BAUD_I2400);
  tx_char(8'hC3);
  #(3.0 * b);
  wr(ADDR_CTRL, CTRL_SOFT_RST | CTRL_START_TX, 4'hF, 1'b0);
  apb.idle(2);
  rm.reset();
  #(fr);
  urx.flush();
  rd_chk(ADDR_STAT, STAT_RESET, "STAT sau soft_rst + start_tx");
  check_model_regs("sau soft_rst + start_tx");
endtask

// D2.03 — spec 5.2 E4 khi đang thu (rx_busy = 1, 2 400 baud): CFG pstrb[0] = 1 và BAUD lane 0, 1 lỗi; CFG lane 1–3, BAUD
//   lane 2, 3, TXDATA, IER không lỗi; khung vẫn nhận đúng; sau khung ghi CFG được.
// Tiêu chí đạt: pslverr đúng; RXDATA đúng; CFG ghi được sau rx_done.
task automatic t_d2_03();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[BAUD_I2400]);
  real fr = real'(frame_bits(c)) * b;
  logic [31:0] s, r;
  bit ok;
  set_watchdog(6.0 * fr);
  tb_start();
  uart_setup(c, BAUD_I2400);
  fork
    utx.send(8'h5A, c, b);
    begin
      wait_stat(ST_RX_BUSY, 1'b1, fr, ok, s);
      check(ok, "rx_busy = 1 trong lúc thu");
      wr(ADDR_CFG,  32'h03, 4'b0001, 1'b1);
      wr(ADDR_CFG,  32'h03, 4'b1111, 1'b1);
      wr(ADDR_CFG,  32'h03, 4'b1110, 1'b0);
      wr(ADDR_BAUD, 32'h0000_6051, 4'b0001, 1'b1);
      wr(ADDR_BAUD, 32'h0000_6051, 4'b0010, 1'b1);
      wr(ADDR_BAUD, 32'h0000_6051, 4'b1100, 1'b0);
      wr(ADDR_TXDATA, 32'h77);
      wr(ADDR_IER, 32'h0);
      cov.sample_err(E4);
      check_model_regs("D2.03 trong lúc thu");
    end
  join
  wait_rx_done(fr, "D2.03", s);
  rd(ADDR_RXDATA, r);
  check_eq(r, 32'h5A, "D2.03 RXDATA");
  check(s[ST_PARITY_ERR] === 1'b0 && s[ST_FRAME_ERR] === 1'b0, "D2.03 không cờ lỗi");
  wr(ADDR_CFG, 32'h03, 4'b0001, 1'b0);
  rd_chk(ADDR_CFG, 32'h03, "CFG ghi được sau khi thu xong");
endtask

// D2.04 — spec 5.2 E5: div_int = 0 sau khi ghép lane (SI-03) báo lỗi, BAUD giữ nguyên; 300 lệnh ghi BAUD ngẫu nhiên
//   (dữ liệu thường có div_int = 0, mọi pstrb) dự đoán bằng mô hình.
// Tiêu chí đạt: pslverr và giá trị BAUD khớp mô hình.
task automatic t_d2_04();
  logic [31:0] d;
  int e;
  set_watchdog(3_000_000.0);
  tb_start();
  wr(ADDR_BAUD, 32'h0000_0000, 4'b0001, 1'b1);   // div_int = {0, 00} = 0
  wr(ADDR_BAUD, 32'h0000_1000, 4'b0011, 1'b1);   // div_int = 0, div_frac = 1
  wr(ADDR_BAUD, 32'h0000_F000, 4'b0010, 1'b0);   // div_int = {0, 0D}
  wr(ADDR_BAUD, 32'h0000_0100, 4'b0011, 1'b0);   // div_int = 0x100
  wr(ADDR_BAUD, 32'h0000_0000, 4'b0010, 1'b1);   // lane 1 = 0 → div_int = 0
  wr(ADDR_BAUD, 32'h0000_0000, 4'b1100, 1'b0);   // chỉ lane 2, 3
  wr(ADDR_BAUD, 32'h0000_0000, 4'b0000, 1'b0);
  cov.sample_err(E5);
  rd_chk(ADDR_BAUD, rm.exp_read(ADDR_BAUD), "BAUD sau chuỗi E5");
  for (int i = 0; i < 300; i++) begin
    d = $urandom;
    if ($urandom_range(0, 1)) d[7:0]  = 8'h00;
    if ($urandom_range(0, 1)) d[11:8] = 4'h0;
    begin
      logic [3:0] st = 4'($urandom);
      e = rm.predict_err(ADDR_BAUD, 1'b1, st, d);
      wr(ADDR_BAUD, d, st, e != E_NONE);
    end
  end
  check_model_regs("D2.04 cuối");
endtask
