// ===== G1: reset, đọc ghi thanh ghi, bit rfu, pstrb (spec 4, 5.1) =====

// D1.01 — spec 4, 5.1: giá trị reset của 7 thanh ghi; 500 giao dịch ngẫu nhiên (địa chỉ hợp lệ và sai, mọi pstrb,
//   khoảng nghỉ ngẫu nhiên giữa giao dịch), pslverr và prdata dự đoán bằng RegModel.
// Tiêu chí đạt: mọi giá trị đọc và pslverr khớp mô hình.
task automatic t_d1_01();
  set_watchdog(3_000_000.0);
  tb_start();
  rd_chk(ADDR_TXDATA, 32'h0,      "reset TXDATA");
  rd_chk(ADDR_RXDATA, 32'h0,      "reset RXDATA");
  rd_chk(ADDR_CFG,    32'h0,      "reset CFG");
  rd_chk(ADDR_CTRL,   32'h0,      "reset CTRL");
  rd_chk(ADDR_STAT,   STAT_RESET, "reset STAT");
  rd_chk(ADDR_BAUD,   BAUD_RESET, "reset BAUD");
  rd_chk(ADDR_IER,    32'h0,      "reset IER");
  apb.idle_mode = 2;
  random_xfers(500, "D1.01");
  apb.idle_mode = 0;
  check_model_regs("D1.01 cuối chuỗi");
endtask

// D1.02 — spec 4, 5.1: bit rfu đọc 0; ghi từng tổ hợp pstrb (16 giá trị) vào TXDATA, CFG, BAUD, IER chỉ đổi byte được
//   phép; pstrb = 0000 không đổi gì; STAT phản ánh tx_dis, rx_dis của CFG.
// Tiêu chí đạt: giá trị đọc khớp mô hình sau từng lệnh ghi.
task automatic t_d1_02();
  logic [11:0] regs [4] = '{ADDR_TXDATA, ADDR_CFG, ADDR_BAUD, ADDR_IER};
  logic [31:0] d;
  int e;
  set_watchdog(3_000_000.0);
  tb_start();
  foreach (regs[i]) begin
    wr(regs[i], 32'hFFFF_FFFF);
    rd_chk(regs[i], rm.exp_read(regs[i]), $sformatf("%s ghi toàn 1, bit rfu = 0", REG_NAME[i]));
  end
  rd_chk(ADDR_STAT, 32'h31, "STAT có tx_dis, rx_dis khi CFG = 0x7F");
  foreach (regs[i]) begin
    for (int s = 0; s < 16; s++) begin
      d = $urandom;
      if (regs[i] == ADDR_BAUD) d[11:0] = 12'h001 + 12'($urandom_range(0, 4094));
      e = rm.predict_err(regs[i], 1'b1, 4'(s), d);
      wr(regs[i], d, 4'(s), e != E_NONE);
      rd_chk(regs[i], rm.exp_read(regs[i]), $sformatf("%s sau ghi strb=%04b data=0x%08h", REG_NAME[i], s, d));
    end
  end
  wr(ADDR_CFG, 32'h0);
  rd_chk(ADDR_STAT, STAT_RESET, "STAT khi CFG = 0");
  check_model_regs("D1.02 cuối");
endtask

// D1.03 — spec 2, 4: presetn giữa lúc đang phát và đang thu đưa mọi thanh ghi về reset, tx = 1, rts_n = 1, irq = 0 trong
//   reset; sau reset phát và thu bình thường.
// Tiêu chí đạt: giá trị reset đúng sau mỗi lần reset; khung sau reset đúng.
task automatic t_d1_03();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  set_watchdog(10_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  wr(ADDR_IER, 32'h7);
  tx_char(8'hA5);
  #(3.5 * b);
  apb.assert_reset();
  #1;
  check(vuart.tx === 1'b1 && vuart.rts_n === 1'b1 && vuart.irq === 1'b0, "tx = 1, rts_n = 1, irq = 0 trong reset (giữa khung TX)");
  wait_cyc(3);
  apb.release_reset();
  rm.reset();
  #(fr);
  urx.flush();
  check_model_regs("sau reset giữa khung TX");
  rd_chk(ADDR_STAT, STAT_RESET, "STAT sau reset giữa khung TX");
  // reset giữa khung RX: dữ liệu 0x00 để phần còn lại của khung không tạo sườn xuống mới
  uart_setup(c, BAUD_I115200);
  fork
    utx.send(8'h00, c, b);
    begin
      #(4.5 * b);
      apb.reset(3);
      rm.reset();
    end
  join
  #(2.0 * b);
  rd_chk(ADDR_STAT, STAT_RESET, "STAT sau reset giữa khung RX");
  rd_chk(ADDR_RXDATA, 32'h0, "RXDATA sau reset giữa khung RX");
  uart_setup(c, BAUD_I115200);
  rx_and_check(8'h96, c, b, "D1.03 khung RX sau reset");
  tx_and_check(8'h69, c, b, "D1.03 khung TX sau reset");
endtask

// D1.04 — spec 4.4: CTRL đọc 0; start_tx cần pstrb[0] = 1, soft_rst cần pstrb[1] = 1; các bit khác của CTRL không có tác dụng.
// Tiêu chí đạt: không có khung khi pstrb[0] = 0; CFG giữ nguyên khi pstrb[1] = 0; CTRL luôn đọc 0.
task automatic t_d1_04();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real fr = real'(frame_bits(c)) * b;
  int n;
  set_watchdog(5_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  wr(ADDR_TXDATA, 32'h5A);
  wr(ADDR_CTRL, 32'hFFFF_FEFE);
  rd_chk(ADDR_CTRL, 32'h0, "CTRL đọc 0");
  wr(ADDR_CTRL, CTRL_START_TX, 4'b1110);
  wr(ADDR_CTRL, CTRL_SOFT_RST, 4'b1101);
  count_tx_falls(2.0 * fr, n);
  check(n == 0, $sformatf("không có khung khi start_tx với pstrb[0] = 0 (thấy %0d sườn xuống)", n));
  check_model_regs("soft_rst với pstrb[1] = 0 không có tác dụng");
  rd_chk(ADDR_STAT, STAT_RESET, "STAT");
  tx_and_check(8'h5A, c, b, "D1.04 start_tx hợp lệ");
endtask
