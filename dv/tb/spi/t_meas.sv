// ===== Test đo đạc (không thuộc suite spi): thêm vào tests_spi_pkg =====
logic g_vcd_on = 1'b0;   // top bật VCD của DUT khi cờ này lên

// MEAS-BAUD — baud tối đa: BAUD = 0x0001 (div_int = 1, div_frac = 0, D = 1) → f_pclk/16 = 1 562 500 baud ở 25 MHz.
//   Hai dạng khung 8N1 và 8E2. TX: 32 ký tự mỗi dạng qua SPI, đo độ rộng bit trên chân tx (UartExtRx).
//   RX: UART ngoài phát ở 1 562 500 baud lệch −2 %, 0, +2 % (16 ký tự mỗi mức), CPU đọc STAT, RXDATA qua SPI.
task automatic t_meas_baud();
  real b = 16.0 * T_PCLK_NS;
  real dl [3] = '{-0.02, 0.0, 0.02};
  real bmin = 1.0e9, bmax = 0.0;
  int ntx = 0, nrx = 0;
  frame_cfg_t cl [2];
  cl[0] = mk_cfg(8, 1'b0, 1'b0);
  cl[1] = mk_cfg(8, 1'b1, 1'b1, 1'b1);
  set_watchdog(100_000_000.0);
  tt_reset();
  foreach (cl[k]) begin
    frame_cfg_t c = cl[k];
    real fr = frame_ns(c, b);
    swr_m(A_BAUD, 32'h0000_0001, "MEAS-BAUD BAUD");
    swr_m(A_CFG, cfg_word(c), "MEAS-BAUD CFG");
    urx.configure(c, b);
    for (int i = 0; i < 32; i++) begin
      logic [7:0] d = 8'($urandom);
      string t = $sformatf("MEAS-BAUD %s TX %0d", cfg_str(c), i);
      rx_frame_t f;
      bit ok;
      spi_tx_char(d, t);
      wait_uo_chk(3, 1'b1, 3.0 * fr, t);
      get_frame(fr, t, ok, f);
      if (ok) begin
        check_frame(f, d, c, b, t);
        if (f.bit_avg < bmin) bmin = f.bit_avg;
        if (f.bit_avg > bmax) bmax = f.bit_avg;
        ntx++;
      end
    end
    foreach (dl[j]) begin
      for (int i = 0; i < 16; i++) begin
        logic [7:0] d = 8'($urandom);
        logic [31:0] s, r;
        string t = $sformatf("MEAS-BAUD %s RX dev %0d%% #%0d", cfg_str(c), int'(100.0 * dl[j]), i);
        sb.expect_frame(d, 1'b0, 1'b0, 1'b0, t);
        wait (vuart.rts_n === 1'b0);
        utx.send(d, c, bit_ns(1562500, dl[j]), 1'b0, 1'b0, 1'b0, 1.0);
        wait_uo_chk(4, 1'b1, fr, {t, " chân rx_done"});
        srd_stat(s, t);
        srd(A_RXDATA, r, ST_OK, t);
        sb.check_rx(r, s);
        nrx++;
      end
    end
  end
  $display("MEAS-BAUD RESULT: BAUD=0x0001 D=1; TX %0d frames, bit width on tx pin %.4f .. %.4f ns (nominal %.1f ns) = %.0f .. %.0f baud; RX %0d frames at 1562500 baud -2/0/+2 %%",
           ntx, bmin, bmax, b, 1.0e9 / bmax, 1.0e9 / bmin, nrx);
endtask

// MEAS-PWR — tải để đo công suất: 115 200 baud 8N1 (BAUD_IDX đổi được), IER = rx_done.
//   CPU (SPI) phát liên tục: ghi TXDATA + start_tx, chờ chân tx_done rồi phát tiếp. UART ngoài phát liên tục vào rx
//   (nghỉ 1 bit giữa khung, tuân rts_n); CPU đọc STAT rồi RXDATA mỗi khi irq lên. Ghi VCD của DUT trong cửa sổ
//   +PWR_US µs (mặc định 2 000) sau khi cấu hình xong, rồi kết thúc mô phỏng ngay cuối cửa sổ.
// MEAS-IDLE — như trên nhưng không có hoạt động UART/SPI trong cửa sổ (chỉ clock chạy, đã cấu hình).
task automatic t_meas_pwr(bit idle);
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  real fr = frame_ns(c, b);
  real win_us = 2000.0;
  int ntx = 0, nrx = 0;
  void'($value$plusargs("PWR_US=%f", win_us));
  set_watchdog(win_us * 1000.0 + 100.0 * fr);
  tt_reset();
  spi_uart_setup(c, g_bi, "MEAS-PWR");
  swr_m(A_IER, IER_RX_DONE, "MEAS-PWR");
  wait_clk(10);
  $display("MEAS-PWR: VCD window %.0f us from t=%0t (%s, %0d baud)", win_us, $time, idle ? "idle" : "continuous load", BAUD_RATE[g_bi]);
  g_vcd_on = 1'b1;
  if (idle) #(win_us * 1000.0);
  else begin
    fork
      begin : tx_thread
        forever begin
          bit ok;
          spi_tx_char(8'($urandom), "MEAS-PWR TX");
          wait_uo(3, 1'b1, 3.0 * fr, ok);
          ntx++;
        end
      end
      begin : rx_thread
        forever begin
          wait (vuart.rts_n === 1'b0);
          utx.send(8'($urandom), c, b, 1'b0, 1'b0, 1'b0, 1.0);
        end
      end
      begin : cpu_rx
        forever begin
          logic [31:0] s, r;
          wait (vtt.irq === 1'b1);
          srd(A_STAT, s, ST_OK, "MEAS-PWR STAT");
          srd(A_RXDATA, r, ST_OK, "MEAS-PWR RXDATA");
          nrx++;
        end
      end
      #(win_us * 1000.0);
    join_any
  end
  $display("MEAS-PWR RESULT: window end t=%0t, window %.0f us; TX %0d frames, CPU read %0d frames in window", $time, win_us, ntx, nrx);
  report();
  $finish;
endtask
