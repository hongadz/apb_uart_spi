// t_plan — test theo docs/testplan.md cho các mục còn Thiếu hoặc mới kiểm Một phần (thanh ghi, pslverr, irq, reset, TX, RX).
// Tên test trùng mã mục trong testplan (REG-xx, ERR-xx, IRQ-xx, RST-xx, TX-xx, RX-xx, SYS-xx).
// Mọi giá trị kỳ vọng lấy từ đặc tả (spec 1.1/1.2) và các diễn giải SI-xx của khung giảng viên (reg_model.sv), không lấy
// từ RTL. Test dùng tiện ích của tests_pkg, h_lib và doi/t_d0_lib.

// ----- Tiện ích riêng -----

// Số chu kỳ pclk của một bit theo BAUD (spec 4.3): 16·div_int + div_frac
function automatic int baud_cycles(logic [15:0] baud);
  return 16 * int'(baud[11:0]) + int'(baud[15:12]);
endfunction

// Phát 0x55 khung 8N1 với BAUD cho trước, đo khoảng cách giữa 10 sườn liên tiếp trên tx (start … bit 7 → stop):
// mỗi bit phải dài đúng 16·div_int + div_frac chu kỳ pclk (spec 4.3: "mọi bit dài đúng 16·D chu kỳ pclk").
task automatic tx_exact_bits(input logic [15:0] baud, input string tag);
  frame_cfg_t c = mk_cfg(8);
  int L = baud_cycles(baud);
  real b = real'(L) * T_PCLK_NS;
  real te [$];
  real t_lim;
  rx_frame_t f;
  bit ok;
  wr(ADDR_BAUD, {16'h0, baud});
  wr(ADDR_CFG, cfg_word(c));
  urx.configure(c, b);
  fork
    begin
      @(negedge vuart.tx);
      te.push_back($realtime);
      repeat (9) begin
        @(vuart.tx);
        te.push_back($realtime);
      end
    end
  join_none
  tx_char(8'h55);
  t_lim = $realtime + 13.0 * b;
  while (te.size() < 10 && $realtime < t_lim) #(b / 4.0);
  check(te.size() == 10, $sformatf("%s: chỉ thấy %0d/10 sườn trên tx", tag, te.size()));
  for (int i = 0; i + 1 < te.size(); i++) begin
    int cyc = int'((te[i + 1] - te[i]) / T_PCLK_NS);
    check(cyc == L, $sformatf("%s: bit %0d dài %0d chu kỳ pclk, đặc tả 16·div_int + div_frac = %0d (BAUD=0x%04h)",
                              tag, i, cyc, L, baud));
  end
  wait_tx_done(3.0 * 10.0 * b + 10_000.0, tag);
  get_frame(2.0 * 10.0 * b, tag, ok, f);
  if (ok) check_frame(f, 8'h55, c, b, tag);
endtask

// ===== 1.1 APB =====

// REG-04 — spec 5.1: thanh ghi chỉ đổi ở sườn kết thúc pha truy cập; pha setup dài nhiều chu kỳ.
// Nội dung kiểm: (1) 3 × 150 giao dịch ngẫu nhiên (địa chỉ đúng và sai, mọi pstrb) với setup_cycles = 2, 3, 4 và idle ngẫu
//   nhiên; (2) ghi IER.tx_done_ie với setup 4 chu kỳ: irq = 0 ở mọi sườn khi psel = 1 (kể cả sườn kết thúc truy cập),
//   = 1 sau ≤ 2 chu kỳ; (3) đọc RXDATA với setup 4 chu kỳ khi rx_done = 1: rts_n giữ 1 ở mọi sườn khi psel = 1.
// Tiêu chí đạt: pslverr, prdata khớp mô hình; irq, rts_n không đổi trước khi pha truy cập kết thúc.
task automatic t_reg_04();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [31:0] s, r;
  int n_edge;
  set_watchdog(30_000_000.0);
  tb_start();
  apb.idle_mode = 2;
  for (int sc = 2; sc <= 4; sc++) begin
    apb.setup_cycles = sc;
    random_xfers(150, $sformatf("REG-04 setup=%0d", sc));
  end
  check_model_regs("REG-04 sau chuỗi pha setup dài");
  // (2) IER
  apb.idle_mode = 0;
  apb.setup_cycles = 1;
  wr(ADDR_IER, 32'h0);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "REG-04: irq = 0 khi IER = 0");
  apb.setup_cycles = 4;
  n_edge = 0;
  fork
    wr(ADDR_IER, IER_TX_DONE);
    begin
      @(posedge vapb.pclk iff vapb.psel === 1'b1);
      while (vapb.psel === 1'b1) begin
        n_edge++;
        check(vuart.irq === 1'b0, $sformatf("REG-04: irq = 1 ở sườn thứ %0d của lệnh ghi IER (penable=%b), trước khi pha truy cập kết thúc",
                                            n_edge, vapb.penable));
        @(posedge vapb.pclk);
      end
    end
  join
  check(n_edge == 5, $sformatf("REG-04: lệnh ghi có %0d sườn với psel = 1, kỳ vọng 5 (4 setup + 1 truy cập)", n_edge));
  wait_cyc(2);
  check(vuart.irq === 1'b1, "REG-04: irq = 1 sau ≤ 2 chu kỳ kể từ khi ghi IER.tx_done_ie");
  apb.setup_cycles = 1;
  wr(ADDR_IER, 32'h0);
  // (3) RXDATA
  uart_setup(c, g_bi);
  utx.send(8'hA7, c, b);
  wait_rx_done(frame_ns(c, b), "REG-04", s);
  wait_cyc(2);
  check(vuart.rts_n === 1'b1, "REG-04: rts_n = 1 khi rx_done = 1");
  apb.setup_cycles = 4;
  n_edge = 0;
  fork
    rd(ADDR_RXDATA, r);
    begin
      @(posedge vapb.pclk iff vapb.psel === 1'b1);
      while (vapb.psel === 1'b1) begin
        n_edge++;
        check(vuart.rts_n === 1'b1, $sformatf("REG-04: rts_n = 0 ở sườn thứ %0d của lệnh đọc RXDATA, trước khi pha truy cập kết thúc", n_edge));
        @(posedge vapb.pclk);
      end
    end
  join
  apb.setup_cycles = 1;
  check_eq(r, 32'hA7, "REG-04: RXDATA đọc với pha setup dài");
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b0, "REG-04: rx_done = 0 sau lệnh đọc RXDATA");
endtask

// REG-06 — spec 5.1: psel = 0 thì không có giao dịch.
// Nội dung kiểm: có rx_done = 1 (khung 0xA5); trong 64 chu kỳ lái pwrite, paddr (7 thanh ghi), pwdata (có start_tx,
//   soft_rst), pstrb = 1111 ngẫu nhiên với psel = penable = 0; đồng thời đếm sườn xuống trên tx.
// Tiêu chí đạt: không có khung trên tx; irq = 0; STAT vẫn rx_done = 1; RXDATA = 0xA5; thanh ghi RW khớp mô hình.
task automatic t_reg_06();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [31:0] s;
  int nf;
  set_watchdog(5_000_000.0);
  tb_start();
  uart_setup(c, g_bi);
  wr(ADDR_TXDATA, 32'h3C);
  utx.send(8'hA5, c, b);
  wait_rx_done(frame_ns(c, b), "REG-06", s);
  fork
    count_tx_falls(64.0 * T_PCLK_NS + 3.0 * frame_ns(c, b), nf);
    begin
      apb.lock.get();
      for (int i = 0; i < 64; i++) begin
        vapb.cb.psel    <= 1'b0;
        vapb.cb.penable <= 1'b0;
        vapb.cb.pwrite  <= 1'($urandom);
        vapb.cb.paddr   <= REG_ADDR[$urandom_range(0, NREG - 1)];
        vapb.cb.pwdata  <= $urandom | 32'h0000_0107;
        vapb.cb.pstrb   <= 4'hF;
        @(vapb.cb);
        check(vuart.irq === 1'b0, "REG-06: irq = 1 khi chỉ lái bus với psel = 0");
      end
      vapb.cb.pwrite <= 1'b0;
      vapb.cb.paddr  <= 12'h0;
      vapb.cb.pwdata <= 32'h0;
      vapb.cb.pstrb  <= 4'h0;
      @(vapb.cb);
      apb.lock.put();
    end
  join
  check(nf == 0, $sformatf("REG-06: %0d sườn xuống trên tx khi psel = 0 (không được có khung)", nf));
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b1 && s[ST_TX_DONE] === 1'b1, $sformatf("REG-06: STAT = 0x%02h, kỳ vọng rx_done = tx_done = 1", s[7:0]));
  check_model_regs("REG-06 sau khi lái bus với psel = 0");
  rd_chk(ADDR_RXDATA, 32'hA5, "REG-06: RXDATA không bị lệnh có psel = 0 đọc mất");
endtask

// REG-19 — spec 4.3: BAUD lớn nhất 0xFFFF (div_int = 4095, div_frac = 15), mỗi bit dài 65 535 chu kỳ pclk.
// Tiêu chí đạt: 9 bit đo được dài đúng 65 535 chu kỳ; khung 0x55 đúng.
task automatic t_reg_19();
  set_watchdog(80_000_000.0);
  tb_start();
  rd_chk(ADDR_BAUD, BAUD_RESET, "REG-19: BAUD reset");
  wr(ADDR_BAUD, 32'h0000_FFFF);
  rd_chk(ADDR_BAUD, 32'h0000_FFFF, "REG-19: BAUD = 0xFFFF đọc lại");
  tx_exact_bits(16'hFFFF, "REG-19 BAUD=0xFFFF");
endtask

// ===== 1.3 pslverr =====

// ERR-03 — spec 5.2 E1: đọc và ghi địa chỉ không căn word nằm trong vùng RXDATA, STAT (0x05–0x07, 0x11–0x13) khi
//   rx_done = parity_err = 1.
// Tiêu chí đạt: pslverr = 1, đọc trả 0; cờ RX không bị xoá (STAT, rts_n, irq giữ nguyên); RXDATA đọc đúng sau đó.
task automatic t_err_03();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [11:0] bad [6] = '{12'h005, 12'h006, 12'h007, 12'h011, 12'h012, 12'h013};
  logic [31:0] s, d;
  set_watchdog(5_000_000.0);
  tb_start();
  uart_setup(c, g_bi);
  wr(ADDR_IER, IER_RX_DONE | IER_ERR);
  utx.send(8'h3C, c, b, 1'b1);
  wait_rx_done(frame_ns(c, b) + 10_000.0, "ERR-03", s);
  check(s[ST_PARITY_ERR] === 1'b1, "ERR-03: parity_err = 1 sau khung sai parity");
  foreach (bad[i]) begin
    rd(bad[i], d, 1'b1);
    check_eq(d, 32'h0, $sformatf("ERR-03: đọc 0x%03h (E1) trả 0", bad[i]));
    wr(bad[i], 32'hFFFF_FFFF, 4'hF, 1'b1);
    cov.sample_err(E1);
    wait_cyc(2);
    rd_stat(s);
    check(s[ST_RX_DONE] === 1'b1 && s[ST_PARITY_ERR] === 1'b1,
          $sformatf("ERR-03: STAT = 0x%02h sau lệnh lỗi tại 0x%03h, cờ RX không được xoá", s[7:0], bad[i]));
    check(vuart.rts_n === 1'b1 && vuart.irq === 1'b1,
          $sformatf("ERR-03: rts_n = %b, irq = %b sau lệnh lỗi tại 0x%03h, kỳ vọng 1, 1", vuart.rts_n, vuart.irq, bad[i]));
  end
  rd_chk(ADDR_RXDATA, 32'h3C, "ERR-03: RXDATA");
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b0 && s[ST_PARITY_ERR] === 1'b0, "ERR-03: đọc RXDATA đúng địa chỉ xoá cờ");
endtask

// ERR-07 — spec 4.4, 5.2, 6.5: CTRL có soft_rst = 1 và start_tx = 1 khi đang phát (tx_done = 0), với 4 pstrb có
//   pstrb[0] = pstrb[1] = 1.
// Tiêu chí đạt: pslverr = 0; tx = 1 sau ≤ 2 chu kỳ; không có khung nào trên tx trong 2 độ dài khung sau đó; STAT = 0x1,
//   thanh ghi về giá trị reset.
task automatic t_err_07();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I9600]);
  real fr = frame_ns(c, b);
  logic [3:0] strbs [4] = '{4'b0011, 4'b0111, 4'b1011, 4'b1111};
  int nf;
  set_watchdog(12.0 * fr);
  tb_start();
  foreach (strbs[k]) begin
    string tag = $sformatf("ERR-07 pstrb=%b", strbs[k]);
    uart_setup(c, BAUD_I9600);
    tx_char(8'hC3);
    #(3.5 * b);
    wr(ADDR_CTRL, CTRL_SOFT_RST | CTRL_START_TX, strbs[k], 1'b0);
    rm.reset();
    wait_cyc(2);
    check(vuart.tx === 1'b1, {tag, ": tx = 1 trong 2 chu kỳ sau soft_rst"});
    count_tx_falls(2.0 * fr, nf);
    check(nf == 0, $sformatf("%s: %0d sườn xuống trên tx sau soft_rst + start_tx (start_tx phải bị bỏ)", tag, nf));
    rd_chk(ADDR_STAT, STAT_RESET, {tag, ": STAT"});
    check_model_regs(tag);
    urx.flush();
  end
endtask

// ERR-10 — spec 5.2 E4: E4 chỉ khi tx_done = 0 hoặc rx_busy = 1; khi rx_done = 1 (kể cả có overrun) mà rx_busy = 0 thì
//   ghi CFG, BAUD không lỗi.
// Tiêu chí đạt: pslverr = 0, CFG và BAUD đọc lại đúng giá trị mới.
task automatic t_err_10();
  frame_cfg_t c = mk_cfg(8, 1, 1, 0);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [31:0] s, r;
  set_watchdog(5_000_000.0);
  tb_start();
  uart_setup(c, g_bi);
  utx.send(8'h96, c, b);
  wait_rx_done(frame_ns(c, b), "ERR-10", s);
  #(b);
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b1 && s[ST_RX_BUSY] === 1'b0 && s[ST_TX_DONE] === 1'b1,
        $sformatf("ERR-10: STAT = 0x%02h, kỳ vọng rx_done = 1, rx_busy = 0, tx_done = 1", s[7:0]));
  wr(ADDR_CFG, cfg_word(mk_cfg(8, 0, 1, 1)), 4'b0001, 1'b0);
  wr(ADDR_BAUD, {16'h0, BAUD_REG[5]}, 4'b0011, 1'b0);
  check_model_regs("ERR-10 sau khi ghi lúc rx_done = 1");
  rd(ADDR_RXDATA, r);
  // overrun: hai khung không đọc, cấu hình mới 8E1 ở 57 600
  c = mk_cfg(8, 0, 1, 1);
  b = bit_ns(BAUD_RATE[5]);
  urx.configure(c, b);
  utx.send(8'h11, c, b);
  utx.send(8'h22, c, b);
  #(b);
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b1 && s[ST_OVERRUN] === 1'b1 && s[ST_RX_BUSY] === 1'b0,
        $sformatf("ERR-10: STAT = 0x%02h, kỳ vọng rx_done = overrun = 1, rx_busy = 0", s[7:0]));
  wr(ADDR_CFG, cfg_word(mk_cfg(7, 1)), 4'b0001, 1'b0);
  wr(ADDR_BAUD, 32'h0000_900D, 4'b0011, 1'b0);
  check_model_regs("ERR-10 sau khi ghi lúc overrun = 1");
  rd_chk(ADDR_RXDATA, 32'h11, "ERR-10: RXDATA giữ khung đầu khi overrun");
endtask

// ERR-12 — spec 5.2: lệnh ghi thoả nhiều điều kiện lỗi cùng lúc (E4 + E5 khi đang phát, E4 + E5 khi đang thu, E3 với
//   TXDATA, E2, E1 không căn word) → một lần pslverr = 1 ở pha truy cập, không thanh ghi nào đổi; khung đang phát/thu
//   không bị ảnh hưởng.
task automatic t_err_12();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[BAUD_I2400]);
  real fr = frame_ns(c, b);
  logic [31:0] s, r;
  rx_frame_t f;
  bit ok;
  set_watchdog(8.0 * fr);
  tb_start();
  uart_setup(c, BAUD_I2400);
  wr(ADDR_TXDATA, 32'h00);
  tx_char(8'h69);
  rd_stat(s);
  check(s[ST_TX_DONE] === 1'b0, "ERR-12: tx_done = 0 sau start_tx");
  wr(ADDR_BAUD, 32'h0000_0000, 4'hF, 1'b1);        // E4 + E5
  wr(ADDR_BAUD, 32'h0000_F000, 4'b0011, 1'b1);     // E4 + E5 (div_int = 0)
  wr(ADDR_CFG,  32'h0000_0000, 4'hF, 1'b1);        // E4
  wr(ADDR_TXDATA, 32'h0000_00AA, 4'hF, 1'b1);      // E3
  wr(ADDR_STAT, 32'h0, 4'hF, 1'b1);                // E2
  wr(12'h015, 32'h0, 4'hF, 1'b1);                  // E1 (không căn word, trong vùng BAUD)
  check_model_regs("ERR-12 khi đang phát");
  wait_tx_done(2.0 * fr, "ERR-12");
  get_frame(fr, "ERR-12", ok, f);
  if (ok) check_frame(f, 8'h69, c, b, "ERR-12 khung phát");
  fork
    utx.send(8'h5A, c, b);
    begin
      wait_stat(ST_RX_BUSY, 1'b1, fr, ok, s);
      check(ok, "ERR-12: rx_busy = 1 khi đang thu");
      wr(ADDR_BAUD, 32'h0000_0000, 4'hF, 1'b1);    // E4 + E5
      wr(ADDR_CFG,  32'h0000_0003, 4'b0001, 1'b1); // E4
      check_model_regs("ERR-12 khi đang thu");
    end
  join
  wait_rx_done(fr, "ERR-12", s);
  rd(ADDR_RXDATA, r);
  check_eq(r, 32'h5A, "ERR-12: RXDATA");
  check(s[ST_PARITY_ERR] === 1'b0 && s[ST_FRAME_ERR] === 1'b0, "ERR-12: khung thu không có cờ lỗi");
endtask

// ===== 1.4 irq =====

// IRQ-05 — spec 7: bật hoặc tắt bit IER khi nguồn ngắt đã sẵn bằng 1 (tx_done, rx_done, parity_err, frame_err, overrun).
// Tiêu chí đạt: irq đổi theo IER trong ≤ 2 chu kỳ; bit IER khác không làm irq lên; đọc RXDATA đưa irq về 0 trong ≤ 2 chu kỳ.
task automatic t_irq_05();
  frame_cfg_t c = mk_cfg(8, 1, 1, 1);
  real b = bit_ns(BAUD_RATE[g_bi]);
  real fr;
  logic [31:0] s, r;
  set_watchdog(10_000_000.0);
  tb_start();
  uart_setup(c, g_bi);
  fr = frame_ns(c, b);
  // tx_done = 1 sẵn
  wr(ADDR_IER, IER_RX_DONE | IER_ERR);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "IRQ-05: irq = 0 khi chỉ có tx_done mà tx_done_ie = 0");
  wr(ADDR_IER, IER_TX_DONE);
  wait_cyc(2);
  check(vuart.irq === 1'b1, "IRQ-05: irq = 1 trong ≤ 2 chu kỳ sau khi bật tx_done_ie (tx_done = 1 sẵn)");
  wr(ADDR_IER, 32'h0);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "IRQ-05: irq = 0 trong ≤ 2 chu kỳ sau khi tắt tx_done_ie");
  // rx_done = 1 sẵn, không lỗi
  utx.send(8'h21, c, b);
  wait_rx_done(fr, "IRQ-05", s);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "IRQ-05: irq = 0 khi IER = 0 dù rx_done = 1");
  wr(ADDR_IER, IER_ERR);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "IRQ-05: irq = 0 với err_ie khi khung không lỗi");
  wr(ADDR_IER, IER_RX_DONE);
  wait_cyc(2);
  check(vuart.irq === 1'b1, "IRQ-05: irq = 1 trong ≤ 2 chu kỳ sau khi bật rx_done_ie (rx_done = 1 sẵn)");
  rd(ADDR_RXDATA, r);
  wait_cyc(2);
  check(vuart.irq === 1'b0, "IRQ-05: irq = 0 trong ≤ 2 chu kỳ sau đọc RXDATA");
  wr(ADDR_IER, 32'h0);
  // parity_err, frame_err (stop 2 = 0), overrun lần lượt sẵn bằng 1
  for (int kind = 0; kind < 3; kind++) begin
    string tag = (kind == 0) ? "parity_err" : (kind == 1) ? "frame_err" : "overrun";
    case (kind)
      0: utx.send(8'h43, c, b, 1'b1);
      1: utx.send(8'h44, c, b, 1'b0, 1'b0, 1'b1);
      default: begin
        utx.send(8'h45, c, b);
        utx.send(8'h46, c, b);
      end
    endcase
    #(b);
    rd_stat(s);
    check(s[ST_RX_DONE] === 1'b1, {"IRQ-05: rx_done = 1 (", tag, ")"});
    wait_cyc(2);
    check(vuart.irq === 1'b0, {"IRQ-05: irq = 0 khi IER = 0 (", tag, ")"});
    wr(ADDR_IER, IER_ERR);
    wait_cyc(2);
    check(vuart.irq === 1'b1, {"IRQ-05: irq = 1 trong ≤ 2 chu kỳ sau khi bật err_ie (", tag, " sẵn)"});
    wr(ADDR_IER, IER_TX_DONE | IER_RX_DONE | IER_ERR);
    rd(ADDR_RXDATA, r);
    wr(ADDR_IER, IER_ERR);
    wait_cyc(2);
    check(vuart.irq === 1'b0, {"IRQ-05: irq = 0 sau đọc RXDATA (", tag, ")"});
    wr(ADDR_IER, 32'h0);
  end
endtask

// IRQ-06 — spec 7: irq là ngắt mức, không có xung nhiễu.
// Nội dung kiểm: song công 120 ký tự mỗi chiều 8E2 ở 115 200 baud, IER = 0x7, 10 % khung RX bị tiêm lỗi, cts_n đổi ngẫu
//   nhiên; theo dõi mọi lần irq đổi mức.
// Tiêu chí đạt: irq không X; mỗi mức của irq kéo dài ≥ 1 chu kỳ pclk; scoreboard song công khớp.
task automatic t_irq_06();
  frame_cfg_t c = mk_cfg(8, 1, 1, 1);
  real t_last;
  int n_glitch = 0, n_chg = 0;
  set_watchdog(200_000_000.0);
  tb_start();
  wr(ADDR_IER, IER_TX_DONE | IER_RX_DONE | IER_ERR);
  t_last = $realtime;
  fork
    forever begin
      @(vuart.irq);
      n_chg++;
      if ($isunknown(vuart.irq)) err("IRQ-06: irq = X");
      if ($realtime - t_last < T_PCLK_NS - 0.01) begin
        n_glitch++;
        if (n_glitch <= 5) info($sformatf("IRQ-06: irq giữ mức %b chỉ %.2f ns (< 1 chu kỳ pclk)", ~vuart.irq, $realtime - t_last));
      end
      t_last = $realtime;
    end
  join_none
  duplex_batch(c, g_bi, 120, 10, "IRQ-06");
  check(n_glitch == 0, $sformatf("IRQ-06: %0d xung nhiễu (mức kéo dài < 1 chu kỳ pclk) trên irq", n_glitch));
  info($sformatf("IRQ-06: irq đổi mức %0d lần", n_chg));
  check(n_chg > 0, "IRQ-06: irq không đổi mức lần nào trong song công với IER = 0x7");
endtask

// ===== 1.5 reset =====

// RST-05 — spec 6.5: soft_rst xoá cờ RX và RXDATA.
// Nội dung kiểm: 8E1, IER = 0x7; khung sai parity rồi khung thứ hai (overrun); ghi soft_rst.
// Tiêu chí đạt: trước reset: rx_done, parity_err, overrun = 1, rts_n = 1, irq = 1; sau reset: STAT = 0x1, RXDATA = 0,
//   IER = 0, irq = 0, rts_n = 0; khung 5N1 sau đó (cấu hình reset) nhận đúng.
task automatic t_rst_05();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [31:0] s;
  set_watchdog(5_000_000.0);
  tb_start();
  uart_setup(c, g_bi);
  wr(ADDR_IER, IER_TX_DONE | IER_RX_DONE | IER_ERR);
  utx.send(8'h11, c, b, 1'b1);
  utx.send(8'h22, c, b);
  #(b);
  rd_stat(s);
  check(s[ST_RX_DONE] === 1'b1 && s[ST_PARITY_ERR] === 1'b1 && s[ST_OVERRUN] === 1'b1,
        $sformatf("RST-05: STAT = 0x%02h trước soft_rst, kỳ vọng rx_done, parity_err, overrun = 1", s[7:0]));
  check(vuart.rts_n === 1'b1 && vuart.irq === 1'b1, "RST-05: rts_n = 1, irq = 1 trước soft_rst");
  soft_reset();
  rd_chk(ADDR_STAT, STAT_RESET, "RST-05: STAT sau soft_rst");
  rd_chk(ADDR_RXDATA, 32'h0, "RST-05: RXDATA sau soft_rst");
  check_model_regs("RST-05 sau soft_rst");
  wait_cyc(2);
  check(vuart.irq === 1'b0, "RST-05: irq = 0 sau soft_rst");
  check(vuart.rts_n === 1'b0, "RST-05: rts_n = 0 sau soft_rst (rx_dis = 0, rx_done = 0)");
  b = bit_ns(BAUD_RATE[BAUD_I115200]);                 // soft_rst đưa BAUD về 0x900D (spec 6.5)
  urx.configure(mk_cfg(5), b);
  rx_and_check(8'h1F, mk_cfg(5), b, "RST-05 khung 5N1 sau soft_rst");
endtask

// RST-06 — spec 6.5: soft_rst không bao giờ báo pslverr.
// Nội dung kiểm: 4 trạng thái (đang phát; chờ cts_n; đang thu; rx_done + overrun) × 8 giá trị pstrb có pstrb[1] = 1,
//   pwdata có soft_rst = 1 và các bit khác ngẫu nhiên (kể cả start_tx).
// Tiêu chí đạt: pslverr = 0; STAT = 0x1, thanh ghi về reset; không có khung thừa trên tx; không có rx_done giả.
task automatic t_rst_06();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  real fr = frame_ns(c, b);
  logic [31:0] s, w;
  bit ok;
  int nf;
  set_watchdog(200_000_000.0);
  tb_start();
  for (int st = 0; st < 4; st++) begin
    for (int k = 0; k < 8; k++) begin
      logic [3:0] strb = {k[2:1], 1'b1, k[0]};
      string tag = $sformatf("RST-06 trạng thái %0d pstrb=%b", st, strb);
      uart_setup(c, g_bi);
      w = $urandom;
      w[8] = 1'b1;
      case (st)
        0: begin
          tx_char(8'h0F);
          #(2.5 * b);
        end
        1: begin
          utx.set_cts_n(1'b1);
          tx_char(8'h0F);
          #(fr);
        end
        2: begin
          fork
            utx.send(8'hFF, c, b);
            begin
              wait_stat(ST_RX_BUSY, 1'b1, fr, ok, s);
              check(ok, {tag, ": rx_busy = 1"});
              #(1.5 * b);
            end
          join_any
        end
        default: begin
          utx.send(8'h12, c, b);
          utx.send(8'h34, c, b);
          #(b);
        end
      endcase
      wr(ADDR_CTRL, w, strb, 1'b0);
      apb.idle(2);
      rm.reset();
      utx.set_cts_n(1'b0);
      count_tx_falls(1.5 * fr, nf);
      check(nf == 0, $sformatf("%s: %0d sườn xuống trên tx sau soft_rst", tag, nf));
      rd_chk(ADDR_STAT, STAT_RESET, {tag, ": STAT"});
      check_model_regs(tag);
      wait fork;
      urx.flush();
    end
  end
endtask

// RST-07 — spec 4.3, 6.5, 2: sau soft_rst và sau presetn giữa một khung với BAUD có div_int, div_frac khác reset, khung
//   phát kế tiếp có mọi bit dài đúng 16·div_int + div_frac chu kỳ (bộ chia baud không mang trạng thái cũ).
task automatic t_rst_07();
  frame_cfg_t c = mk_cfg(8);
  logic [15:0] bd = 16'hB028;
  real b = real'(baud_cycles(bd)) * T_PCLK_NS;
  set_watchdog(20_000_000.0);
  tb_start();
  wr(ADDR_BAUD, {16'h0, bd});
  wr(ADDR_CFG, cfg_word(c));
  urx.configure(c, b);
  tx_char(8'h96);
  #(3.3 * b + 7.0);
  soft_reset();
  #(10.0 * b);
  urx.flush();
  tx_exact_bits(bd, "RST-07 sau soft_rst");
  tx_char(8'h96);
  #(4.7 * b + 13.0);
  apb.reset(3);
  rm.reset();
  #(10.0 * b);
  urx.flush();
  tx_exact_bits(bd, "RST-07 sau presetn");
endtask

// ===== 2. TX =====

// TX-05 — spec 4.3: bộ chia phân số; mỗi bit dài đúng 16·div_int + div_frac chu kỳ (đo từng bit, không lấy trung bình).
// Nội dung kiểm: 10 giá trị BAUD của bảng tốc độ và 6 giá trị div_frac khác (0, 1, 8, 15).
task automatic t_tx_05();
  logic [15:0] extra [6] = '{16'h000D, 16'h1002, 16'hF002, 16'h8064, 16'h7123, 16'hF0FF};
  set_watchdog(200_000_000.0);
  tb_start();
  foreach (BAUD_REG[i]) tx_exact_bits(BAUD_REG[i], $sformatf("TX-05 %0d baud", BAUD_RATE[i]));
  foreach (extra[i]) tx_exact_bits(extra[i], $sformatf("TX-05 BAUD=0x%04h", extra[i]));
endtask

// TX-06 — spec 4.3: hệ số chia nhỏ nhất (div_int = 1, 2); BAUD hợp lệ khi div_int ≠ 0.
// Tiêu chí đạt: mỗi bit dài đúng 16·div_int + div_frac chu kỳ; khung nhận về qua rx ở D = 1 và D = 2 đúng.
task automatic t_tx_06();
  logic [15:0] bds [5] = '{16'h0001, 16'h1001, 16'hF001, 16'h0002, 16'h8002};
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  set_watchdog(20_000_000.0);
  tb_start();
  foreach (bds[i]) tx_exact_bits(bds[i], $sformatf("TX-06 BAUD=0x%04h", bds[i]));
  foreach (bds[i]) begin
    real b = real'(baud_cycles(bds[i])) * T_PCLK_NS;
    wr(ADDR_BAUD, {16'h0, bds[i]});
    wr(ADDR_CFG, cfg_word(c));
    for (int k = 0; k < 4; k++)
      rx_and_check(8'($urandom), c, b, $sformatf("TX-06 RX BAUD=0x%04h #%0d", bds[i], k));
  end
endtask

// TX-10 — spec 6.3: cts_n không đồng bộ với pclk, đổi ngẫu nhiên (cả xung ngắn dưới 1 chu kỳ) trong lúc phát 40 ký tự.
// Tiêu chí đạt: mọi khung đúng (cts_n giữa khung không cắt khung); không có khung thừa; mỗi start bit chỉ xuất hiện khi
//   cts_n đã bằng 0 trong khoảng ≤ 1 tick + 6 chu kỳ trước đó.
task automatic t_tx_10();
  frame_cfg_t c = mk_cfg(8);
  int bi = g_bi;
  real b = bit_ns(BAUD_RATE[bi]);
  real fr = frame_ns(c, b);
  real tol = b / 16.0 + 6.0 * T_PCLK_NS;
  real t_ev [$];
  bit  v_ev [$];
  bit  done = 1'b0;
  set_watchdog(400.0 * fr);
  tb_start();
  uart_setup(c, bi);
  t_ev.push_back($realtime);
  v_ev.push_back(1'b0);
  fork
    while (!done) begin
      #(real'($urandom_range(300, 2000)) * fr / 1000.0 + real'($urandom_range(0, 39)) + 0.37);
      if (!done) begin
        utx.set_cts_n(1'b1);
        t_ev.push_back($realtime);
        v_ev.push_back(1'b1);
        if ($urandom_range(0, 3) == 0) #(real'($urandom_range(3, 39)) + 0.21);
        else #(real'($urandom_range(3, 1500)) * fr / 1000.0 + 0.53);
        utx.set_cts_n(1'b0);
        t_ev.push_back($realtime);
        v_ev.push_back(1'b0);
      end
    end
  join_none
  for (int i = 0; i < 40; i++) begin
    logic [7:0] d = 8'($urandom);
    rx_frame_t f;
    bit ok, low_seen;
    string tag = $sformatf("TX-10 #%0d", i);
    tx_char(d);
    wait_tx_done(6.0 * fr + 100_000.0, tag);
    get_frame(2.0 * fr, tag, ok, f);
    if (ok) begin
      check_frame(f, d, c, b, tag);
      // cts_n có bằng 0 tại thời điểm nào đó trong [t_start − tol, t_start] không
      low_seen = 1'b0;
      foreach (t_ev[j]) begin
        real t_from = t_ev[j];
        real t_to   = (j + 1 < t_ev.size()) ? t_ev[j + 1] : $realtime;
        if (v_ev[j] == 1'b0 && t_to >= f.t_start - tol && t_from <= f.t_start) low_seen = 1'b1;
      end
      check(low_seen, $sformatf("%s: start bit tại %.1f ns khi cts_n = 1 suốt %.1f ns trước đó", tag, f.t_start, tol));
    end
  end
  done = 1'b1;
  utx.set_cts_n(1'b0);
  #(2.0 * fr);
  check(urx.pending() == 0, $sformatf("TX-10: %0d khung thừa trên tx", urx.pending()));
endtask

// TX-12 — spec 5.2, 6.3: start_tx khi cts_n = 1 (đang chờ, tx_done = 0) rồi ghi CFG (tx_dis = 1), BAUD, TXDATA, CTRL.
// Tiêu chí đạt: CFG, BAUD: E4; TXDATA, CTRL start_tx: E3; không có khung khi cts_n = 1; hạ cts_n: khung 0x5A đúng.
task automatic t_tx_12();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  real fr = frame_ns(c, b);
  logic [31:0] s;
  rx_frame_t f;
  bit ok;
  int nf;
  set_watchdog(30.0 * fr);
  tb_start();
  uart_setup(c, g_bi);
  utx.set_cts_n(1'b1);
  tx_char(8'h5A);
  rd_stat(s);
  check(s[ST_TX_DONE] === 1'b0, "TX-12: tx_done = 0 khi đang chờ cts_n");
  wr(ADDR_CFG, cfg_word(mk_cfg(8, 0, 0, 0, 1'b1)), 4'b0001, 1'b1);
  wr(ADDR_BAUD, 32'h0000_6051, 4'b0011, 1'b1);
  wr(ADDR_TXDATA, 32'h0000_00A5, 4'b0001, 1'b1);
  wr(ADDR_CTRL, CTRL_START_TX, 4'b0001, 1'b1);
  rd_stat(s);
  check(s[ST_TX_DIS] === 1'b0 && s[ST_TX_DONE] === 1'b0, $sformatf("TX-12: STAT = 0x%02h, tx_dis = 0, tx_done = 0", s[7:0]));
  check_model_regs("TX-12 khi đang chờ cts_n");
  count_tx_falls(3.0 * fr, nf);
  check(nf == 0, $sformatf("TX-12: %0d sườn xuống trên tx khi cts_n = 1", nf));
  utx.set_cts_n(1'b0);
  wait_tx_done(3.0 * fr, "TX-12");
  get_frame(fr, "TX-12", ok, f);
  if (ok) check_frame(f, 8'h5A, c, b, "TX-12");
endtask

// ===== 3. RX =====

// RX-04 — spec 6.2: xung nhiễu ngắn (0,2 bit, đặt ở 0,12–0,32 bit, xa điểm lấy mẫu giữa bit) trong từng bit của khung
//   (start, dữ liệu, parity, stop); thêm xung thấp 0,2 bit ở nửa sau stop bit cuối (sau điểm lấy mẫu).
// Nội dung kiểm: 24 dạng khung ở 115 200 baud, mỗi vị trí bit một khung; 4 dạng ở 9 600 baud.
// Tiêu chí đạt: RXDATA đúng, không cờ lỗi; sau mỗi khung không có rx_done hoặc rx_busy giả.
task automatic t_rx_04();
  logic [31:0] s, r;
  set_watchdog(500_000_000.0);
  tb_start();
  for (int bsel = 0; bsel < 2; bsel++) begin
    int bi = (bsel == 0) ? g_bi : BAUD_I9600;
    real b = bit_ns(BAUD_RATE[bi]);
    int ncfg = (bsel == 0) ? 24 : 4;
    poll_gap_ns = b / 16.0;
    for (int i = 0; i < ncfg; i++) begin
      frame_cfg_t c = (bsel == 0) ? cfg_of_index(i) : cfg_of_index(6 * i + 5);
      int n = frame_bits(c);
      uart_setup(c, bi);
      for (int k = 0; k <= n; k++) begin
        logic [7:0] d = 8'($urandom);
        string tag = $sformatf("RX-04 %0d %s xung ở bit %0d", BAUD_RATE[bi], cfg_str(c), k);
        if (k < n) send_spike(d, c, b, k, 0.12, 0.20);
        else send_spike(d, c, b, n - 1, 0.70, 0.20);
        wait_rx_done(2.0 * b + 10_000.0, tag, s);
        rd(ADDR_RXDATA, r);
        check_eq(r, {24'h0, data_mask(c, d)}, {tag, ": RXDATA"});
        check(s[ST_PARITY_ERR] === 1'b0 && s[ST_FRAME_ERR] === 1'b0 && s[ST_OVERRUN] === 1'b0,
              $sformatf("%s: STAT = 0x%02h có cờ lỗi", tag, s[7:0]));
        #(1.5 * b);
        rd_stat(s);
        check(s[ST_RX_DONE] === 1'b0 && s[ST_RX_BUSY] === 1'b0,
              $sformatf("%s: STAT = 0x%02h, có khung giả sau khung", tag, s[7:0]));
      end
      cov.sample_frame(c, bi);
    end
  end
  poll_gap_ns = 0.0;
endtask

// RX-09 — spec 4.5, 6.2: đọc RXDATA quanh thời điểm khung thứ hai hoàn tất khi rx_done = 1 (quét −24 … +24 chu kỳ).
// Tiêu chí đạt (không phụ thuộc cách hiện thực): lệnh đọc luôn trả khung đầu; sau đó hoặc (A) khung hai nằm trong RXDATA,
//   rx_done = 1, overrun = 0; hoặc (B) khung hai bị bỏ nhưng overrun đã được báo (irq với err_ie lên ít nhất một lần).
//   Khung mất mà không có overrun là lỗi.
task automatic t_rx_09();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  real fr = frame_ns(c, b);
  logic [31:0] s, r1, r2;
  int n_irq = 0, n_a = 0, n_b = 0;
  set_watchdog(200.0 * fr);
  tb_start();
  uart_setup(c, g_bi);
  wr(ADDR_IER, IER_ERR);
  fork
    forever begin
      @(posedge vuart.irq);
      n_irq++;
    end
  join_none
  for (int off = -24; off <= 24; off++) begin
    logic [7:0] d1 = 8'($urandom), d2 = 8'($urandom);
    int irq0;
    string tag = $sformatf("RX-09 lệch %0d chu kỳ", off);
    utx.send(d1, c, b);
    wait_rx_done(fr, tag, s);
    irq0 = n_irq;   // chụp trước khi khung hai bắt đầu: overrun có thể báo trước lệnh đọc
    fork
      utx.send(d2, c, b);
      begin
        real t_fall = $realtime;
        real t_lau = t_fall + (real'(frame_bits(c)) - 0.5) * b + real'(off - 2) * T_PCLK_NS;
        if (t_lau > $realtime) #(t_lau - $realtime);
        rd(ADDR_RXDATA, r1);
      end
    join
    #(2.0 * b);
    rd_stat(s);
    check_eq(r1, {24'h0, d1}, {tag, ": lệnh đọc trả khung đầu"});
    if (s[ST_RX_DONE] === 1'b1) begin
      n_a++;
      check(s[ST_OVERRUN] === 1'b0, $sformatf("%s: overrun = 1 dù khung hai đã vào RXDATA sau lệnh đọc", tag));
      rd(ADDR_RXDATA, r2);
      check_eq(r2, {24'h0, d2}, {tag, ": RXDATA khung hai"});
    end else begin
      n_b++;
      check(n_irq > irq0, $sformatf("%s: khung hai 0x%02h bị mất mà không có overrun (irq err_ie không lên)", tag, d2));
    end
  end
  info($sformatf("RX-09: %0d lần khung hai được nhận, %0d lần bị bỏ có overrun", n_a, n_b));
endtask

// RX-02 — spec 6.2 (ngoài yêu cầu ±2 %): biên dung sai ±3,0 % cho 24 dạng khung ở 115 200 và 9 600 baud. Bộ thu 16×
//   lấy mẫu giữa bit có biên lý thuyết 3,80 % (n = 12) … 6,73 % (n = 7). Test thuộc bộ plan_p3.
task automatic t_rx_02();
  real dls [2] = '{-0.03, 0.03};
  set_watchdog(2_000_000_000.0);
  tb_start();
  foreach (dls[j]) begin
    rx_sweep(g_bi, dls[j], 2, $sformatf("RX-02 %0d δ=%.1f%%", BAUD_RATE[g_bi], 100.0 * dls[j]));
    rx_sweep(BAUD_I9600,   dls[j], 2, $sformatf("RX-02 9600 δ=%.1f%%", 100.0 * dls[j]));
  end
endtask

// RX-19 — spec 4.3 (cộng điểm): bộ thu ở 230 400, 460 800, 921 600 baud, 24 dạng khung, δ ∈ {−2 %, 0, +2 %}.
task automatic t_rx_19();
  real dls [3] = '{-0.02, 0.0, 0.02};
  set_watchdog(2_000_000_000.0);
  tb_start();
  for (int bi = 7; bi < BAUD_N; bi++)
    foreach (dls[j]) rx_sweep(bi, dls[j], 2, $sformatf("RX-19 %0d δ=%.1f%%", BAUD_RATE[bi], 100.0 * dls[j]));
endtask

// ===== 4. Tích hợp =====

// SYS-03 — spec 1, 6: vòng lặp tx → rx (testbench nối tx vào rx), 24 dạng khung ở 9 600, 57 600, 115 200 baud.
// Tiêu chí đạt: RXDATA = TXDATA (cắt theo data_bits), không cờ lỗi, tx_done = 1; khung trên tx đúng.
task automatic t_sys_03();
  int bis [3] = '{BAUD_I9600, 5, g_bi};
  logic [31:0] s, r;
  set_watchdog(1_000_000_000.0);
  tb_start();
  fork
    forever begin
      @(vuart.tx);
      vuart.rx = vuart.tx;
    end
  join_none
  foreach (bis[j]) begin
    real b = bit_ns(BAUD_RATE[bis[j]]);
    for (int i = 0; i < 24; i++) begin
      frame_cfg_t c = cfg_of_index(i);
      logic [7:0] d = 8'($urandom);
      string tag = $sformatf("SYS-03 %0d %s 0x%02h", BAUD_RATE[bis[j]], cfg_str(c), d);
      rx_frame_t f;
      bit ok;
      uart_setup(c, bis[j]);
      tx_char(d);
      wait_rx_done(3.0 * frame_ns(c, b) + 10_000.0, tag, s);
      rd(ADDR_RXDATA, r);
      check_eq(r, {24'h0, data_mask(c, d)}, {tag, ": RXDATA vòng lặp"});
      check(s[ST_PARITY_ERR] === 1'b0 && s[ST_FRAME_ERR] === 1'b0 && s[ST_OVERRUN] === 1'b0,
            $sformatf("%s: STAT = 0x%02h có cờ lỗi", tag, s[7:0]));
      wait_tx_done(frame_ns(c, b), tag);
      get_frame(frame_ns(c, b), tag, ok, f);
      if (ok) check_frame(f, d, c, b, tag);
      cov.sample_frame(c, bis[j]);
    end
  end
endtask

// ===== Độ lệch khi truyền liên tục ở tốc độ cao =====

// TX-20 — spec 4.3 ("mọi bit dài đúng 16·D chu kỳ pclk"; sai số tốc độ so với danh định trong ±1 % ở 25 MHz), 6.1:
//   DUT phát liên tục 100 ký tự ngẫu nhiên mỗi dạng khung (5N1, 8N1, 8O1, 8E2) ở 115 200, 230 400, 460 800, 921 600 baud.
//   CPU nạp ký tự kế tiếp ngay khi irq (tx_done_ie) lên. Testbench ghi mọi sườn trên tx (đơn vị chu kỳ pclk).
// Tiêu chí đạt:
//   (1) trong mỗi khung, mọi sườn nằm đúng ở bội số của L = 16·div_int + div_frac tính từ sườn start: độ lệch tích luỹ
//       trong khung bằng 0 chu kỳ, ở khung đầu cũng như khung thứ 100 (bộ chia không trôi theo số khung đã phát);
//   (2) stop bit đủ dài: start của khung sau cách start của khung trước ≥ n·L (n = số bit từ start tới stop cuối);
//   (3) sai số tốc độ (1/baud − L·T)/(1/baud) trong ±1 %; độ trôi tích luỹ tới giữa stop bit cuối được in ra;
//   (4) bộ thu ngoài lấy mẫu giữa bit theo tốc độ danh định nhận đúng mọi khung; số khung bằng số ký tự đã nạp.
task automatic t_tx_20();
  int bis [4]  = '{6, 7, 8, 9};
  frame_cfg_t cfgs [4] = '{mk_cfg(5), mk_cfg(8), mk_cfg(8, 0, 1, 0), mk_cfg(8, 1, 1, 1)};   // 5N1, 8N1, 8O1, 8E2
  int N = 100;
  set_watchdog(200_000_000.0);
  tb_start();
  wr(ADDR_IER, IER_TX_DONE);
  foreach (bis[j]) begin
    int   bi    = bis[j];
    int   L     = baud_cycles(BAUD_REG[bi]);
    real  b_nom = bit_ns(BAUD_RATE[bi]);
    real  err   = (b_nom - real'(L) * T_PCLK_NS) / b_nom;      // > 0: DUT nhanh hơn danh định
    check(err < 0.01 && err > -0.01,
          $sformatf("TX-20 %0d baud: sai số tốc độ %.3f %% (L = %0d chu kỳ) vượt ±1 %%", BAUD_RATE[bi], 100.0 * err, L));
    foreach (cfgs[q]) begin
      frame_cfg_t c = cfgs[q];
      int    n   = frame_bits(c);
      string tag = $sformatf("TX-20 %0d %s", BAUD_RATE[bi], cfg_str(c));
      longint te [$];                 // thời điểm sườn (chu kỳ pclk)
      bit     tv [$];                 // mức sau sườn
      logic [7:0] ds [$];
      bit stop_mon = 0;
      int n_frames = 0, max_dev = 0, min_gap = 1 << 30, max_gap = 0;
      longint t_prev = -1;
      uart_setup(c, bi);
      urx.flush();
      fork
        begin
          while (!stop_mon) begin
            @(vuart.tx or stop_mon);
            if (!stop_mon) begin
              te.push_back(longint'($realtime / T_PCLK_NS + 0.5));
              tv.push_back(vuart.tx);
            end
          end
        end
      join_none
      for (int i = 0; i < N; i++) begin
        logic [7:0] d = 8'($urandom);
        ds.push_back(data_mask(c, d));
        if (vuart.irq !== 1'b1) begin
          fork : w
            wait (vuart.irq === 1'b1);
            #(4.0 * real'(n * L) * T_PCLK_NS);
          join_any
          disable w;
          check(vuart.irq === 1'b1, $sformatf("%s ký tự %0d: irq (tx_done) không lên", tag, i));
          wait_cyc(1);                                  // irq đổi giữa hai sườn: đồng bộ lại với pclk trước khi ghi APB
        end
        tx_char(d);
        wait_cyc(3);                                    // spec 7: irq phản ánh tx_done = 0 sau ≤ 2 chu kỳ
      end
      wait_tx_done(4.0 * real'(n * L) * T_PCLK_NS, tag);
      #(2.0 * b_nom);
      stop_mon = 1;
      #1;
      // Tách khung: sườn xuống khi đường đang nghỉ mở một khung dài n·L chu kỳ
      for (int k = 0; k < te.size(); ) begin
        longint t0 = te[k];
        if (tv[k] !== 1'b0) begin
          check(0, $sformatf("%s: sườn lên lạc ở chu kỳ %0d (ngoài khung)", tag, te[k]));
          k++;
          continue;
        end
        if (t_prev >= 0) begin
          int gap = int'(t0 - t_prev) - n * L;           // thời gian nghỉ sau stop bit cuối
          check(gap >= 0, $sformatf("%s khung %0d: start sau %0d chu kỳ, ngắn hơn n·L = %0d (stop bit bị cắt)",
                                    tag, n_frames, int'(t0 - t_prev), n * L));
          if (gap < min_gap) min_gap = gap;
          if (gap > max_gap) max_gap = gap;
        end
        k++;
        while (k < te.size() && te[k] - t0 < longint'(n * L)) begin
          int dt  = int'(te[k] - t0);
          int dev = dt - (dt + L / 2) / L * L;           // lệch so với bội số gần nhất của L
          if (dev < 0) dev = -dev;
          if (dev > max_dev) max_dev = dev;
          check(dev == 0, $sformatf("%s khung %0d: sườn ở %0d chu kỳ sau start, không phải bội số của L = %0d (lệch %0d)",
                                    tag, n_frames, dt, L, dev));
          k++;
        end
        t_prev = t0;
        n_frames++;
      end
      check(n_frames == N, $sformatf("%s: thấy %0d khung trên tx, đã nạp %0d ký tự", tag, n_frames, N));
      foreach (ds[i]) begin
        rx_frame_t f;
        bit ok;
        get_frame(2.0 * b_nom, $sformatf("%s khung %0d", tag, i), ok, f);
        if (ok) check_frame(f, ds[i], c, b_nom, $sformatf("%s khung %0d", tag, i));
      end
      info($sformatf("%s: %0d khung, L = %0d chu kỳ, sai số tốc độ %.3f %%, trôi tới giữa stop cuối %.3f bit, lệch sườn lớn nhất %0d chu kỳ, nghỉ giữa khung %0d…%0d chu kỳ",
                     tag, n_frames, L, 100.0 * err, err * (real'(n) - 0.5), max_dev, min_gap, max_gap));
    end
  end
endtask

// RX-20 — spec 6.2 (nhận đúng ở ±2,0 %, về IDLE ở giữa stop bit cuối), 4.3: bên ngoài phát 100 khung liền nhau, không
//   nghỉ giữa các khung, ở 115 200 … 921 600 baud với δ ∈ {−2 %, 0, +2 %}, dạng 5N1, 8N1, 8O1, 8E2; CPU đọc từng khung.
// Tiêu chí đạt: đủ 100 khung, dữ liệu đúng, không parity_err, frame_err, overrun ở mọi khung (bộ thu đồng bộ lại ở mỗi
//   start bit nên độ lệch không tích luỹ qua các khung).
task automatic t_rx_20();
  int  bis [4]  = '{6, 7, 8, 9};
  frame_cfg_t cfgs [4] = '{mk_cfg(5), mk_cfg(8), mk_cfg(8, 0, 1, 0), mk_cfg(8, 1, 1, 1)};   // 5N1, 8N1, 8O1, 8E2
  real dls [3]  = '{-0.02, 0.0, 0.02};
  set_watchdog(200_000_000.0);
  tb_start();
  foreach (bis[j])
    foreach (dls[m])
      foreach (cfgs[q]) begin
        frame_cfg_t c = cfgs[q];
        real b = bit_ns(BAUD_RATE[bis[j]], dls[m]);
        uart_setup(c, bis[j]);
        poll_gap_ns = 0.0;
        rx_burst(c, b, 100, $sformatf("RX-20 %0d δ=%.0f%% %s", BAUD_RATE[bis[j]], 100.0 * dls[m], cfg_str(c)));
      end
endtask
