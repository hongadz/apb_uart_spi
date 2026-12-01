// ===== G7: song công (spec 1, 6) =====

// D7.01 — spec 1, 6: song công 1 000 ký tự mỗi chiều ở 115 200 baud 8N1; bên ngoài tuân rts_n, CPU tuân cts_n (cts_n
//   ngẫu nhiên lên 1 giữa các khung).
// Tiêu chí đạt: 2 000 khung đúng, không cờ lỗi, không overrun.
task automatic t_d7_01();
  set_watchdog(2.0e9);
  tb_start();
  duplex_batch(mk_cfg(8), BAUD_I115200, 1000, 0, "D7.01");
  #(12.0 * bit_ns(BAUD_RATE[BAUD_I115200]));
  check(urx.pending() == 0, $sformatf("không có khung thừa trên tx (%0d)", urx.pending()));
endtask

// D7.02 — spec 1, 6: song công 4 đợt × 250 ký tự, mỗi đợt một dạng khung và tốc độ ngẫu nhiên (19 200 … 115 200), 10 %
//   khung RX bị tiêm lỗi parity hoặc stop bit.
// Tiêu chí đạt: mọi khung TX đúng; RXDATA và cờ lỗi đúng với từng khung RX.
task automatic t_d7_02();
  frame_cfg_t c;
  int bi;
  set_watchdog(4.0e9);
  tb_start();
  for (int k = 0; k < 4; k++) begin
    c  = random_cfg();
    bi = $urandom_range(3, 6);
    duplex_batch(c, bi, 250, 10, $sformatf("D7.02 đợt %0d %s %0d", k, cfg_str(c), BAUD_RATE[bi]));
    #(12.0 * bit_ns(BAUD_RATE[bi]));
    check(urx.pending() == 0, $sformatf("đợt %0d: không có khung thừa trên tx (%0d)", k, urx.pending()));
  end
endtask
