// t_spi — test của cầu SPI → APB trong wrapper tt_um_hust_apb_uart theo docs/testplan.md mục 5 (SPI-01 … SPI-25).
// Testbench chỉ dùng chân của wrapper. Đặc tả dùng (spec 1.1 mục 2, 11; docs/spi_protocol.md):
//   mode 0, MSB trước, khung cố định 56 bit cho một lần cs_n = 0; B0 = {rw, cmd[6:4] = 000, a[3:0]}, paddr = {a, 2'b00};
//   MISO: B0, B1 = 0x00; B2–B5 = prdata khi đọc, 0x00 khi ghi; B6 = {6'b0, cmd_err, pslverr};
//   đọc: giao dịch APB ngay sau sườn lên SCLK thứ 8, prdata chốt trong B1 (trước bit 16);
//   ghi: giao dịch APB sau sườn lên thứ 48, pstrb = 4'hF, pslverr ở bit 55;
//   cmd[6:4] ≠ 000: không có giao dịch APB, cmd_err = 1; a > 6: pslverr = 1 (E1);
//   cs_n lên trước bit 56: huỷ khung; ghi chưa tới bit 48 không có tác dụng; đọc đã qua bit 8 vẫn có tác dụng phụ;
//   MISO = 0 khi cs_n = 1; f_SCLK ≤ f_pclk/10.

// Thu một khung UART vào rx (bên ngoài phát) để có rx_done = 1; chờ chân rx_done
task automatic rx_one(logic [7:0] d, frame_cfg_t c, real b, string tag);
  utx.send(d, c, b);
  wait_uo_chk(4, 1'b1, 4.0 * b + 20_000.0, {tag, ": chân rx_done"});
endtask

// Chuỗi khung SPI ngẫu nhiên dự đoán bằng RegModel khi UART rảnh (tx_done = 1, rx_busy = 0):
//   a ∈ 0 … 15, đọc hoặc ghi, abort_pct % khung bị huỷ ở bit 1 … 55, err_pct % khung có cmd[6:4] ≠ 000;
//   CTRL chỉ ghi với start_tx = soft_rst = 0. Mỗi khung so MISO với kỳ vọng ở mọi bit đã truyền (B2–B5 của lệnh đọc có
//   cmd_err không được đặc tả nên không so). verify = 1: sau mỗi khung bị huỷ, đọc đầy đủ lại thanh ghi đó.
task automatic spi_random(int n, int abort_pct, int err_pct, bit verify, string tag);
  for (int i = 0; i < n; i++) begin
    logic [3:0]  a   = 4'($urandom);
    bit          rw  = 1'($urandom);
    logic [2:0]  mid = ($urandom_range(0, 99) < err_pct) ? 3'($urandom_range(1, 7)) : 3'b000;
    int          k   = ($urandom_range(0, 99) < abort_pct) ? $urandom_range(1, 55) : SPI_BITS;
    logic [31:0] d   = $urandom;
    logic [11:0] pa  = spi_addr(a);
    logic [31:0] rv;
    logic [55:0] m, exp, mask;
    int e;
    string t = $sformatf("%s #%0d %s a=%0d cmd[6:4]=%0d bit=%0d", tag, i, rw ? "ghi" : "đọc", a, mid, k);
    if (a == A_CTRL) begin
      d[0] = 1'b0;
      d[8] = 1'b0;
    end
    e  = rm.predict_err(pa, rw, 4'hF, d);
    rv = rm.is_valid_addr(pa) ? rm.exp_read(pa) : 32'h0;
    spi.frame(spi_cmd(rw, a, mid), rw ? d : 32'h0, k, m);
    exp  = {16'h0, (!rw && mid == 3'b000) ? rv : 32'h0, 6'b0, mid != 3'b000, (mid == 3'b000) && (e != E_NONE)};
    mask = {16'hFFFF, (!rw && mid != 3'b000) ? 32'h0 : 32'hFFFF_FFFF, 8'hFF};
    check_miso(m, exp, mask, k, t);
    if (rw && mid == 3'b000 && k >= 48 && e == E_NONE) rm.apply_write(pa, 4'hF, d);
    if (verify && k < SPI_BITS && rm.is_valid_addr(pa))
      srd_chk(a, rm.exp_read(pa), {t, ": đọc lại sau khung huỷ"});
  end
endtask

// SPI-01 — spec 11: ghi đủ 7 địa chỉ (4 lượt, dữ liệu ngẫu nhiên; lượt đầu BAUD có div_int = 0 → E5); sau mỗi lệnh ghi đọc
//   lại 5 thanh ghi RW/CTRL.
// Tiêu chí đạt: MISO B0–B5 = 0, B6 đúng (E2 cho RXDATA, STAT; E5); thanh ghi khớp mô hình (pstrb = 4'hF).
task automatic t_spi_01();
  set_watchdog(40_000_000.0);
  tt_reset();
  for (int rep = 0; rep < 4; rep++) begin
    for (int a = 0; a < 7; a++) begin
      logic [31:0] d = $urandom;
      string t = $sformatf("SPI-01 lượt %0d a=%0d", rep, a);
      if (a == A_CTRL) begin
        d[0] = 1'b0;
        d[8] = 1'b0;
      end
      if (a == A_BAUD && rep == 0) d[11:0] = 12'h000;
      if (a == A_BAUD && rep != 0 && d[11:0] == 12'h000) d[0] = 1'b1;
      swr_m(4'(a), d, t);
      check_regs_spi(t);
    end
  end
endtask

// SPI-02 — spec 4, 11: đọc đủ 7 địa chỉ: giá trị reset; giá trị đã ghi; RXDATA, STAT khi có khung nhận qua chân rx.
// Tiêu chí đạt: MISO B0, B1 = 0, B2–B5 = prdata, B6 = 0x00; đọc RXDATA qua SPI xoá rx_done.
task automatic t_spi_02();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[g_bi]);
  set_watchdog(20_000_000.0);
  tt_reset();
  srd_chk(A_TXDATA, 32'h0,       "SPI-02 reset TXDATA");
  srd_chk(A_RXDATA, 32'h0,       "SPI-02 reset RXDATA");
  srd_chk(A_CFG,    32'h0,       "SPI-02 reset CFG");
  srd_chk(A_CTRL,   32'h0,       "SPI-02 reset CTRL");
  srd_chk(A_STAT,   STAT_RESET,  "SPI-02 reset STAT");
  srd_chk(A_BAUD,   BAUD_RESET,  "SPI-02 reset BAUD");
  srd_chk(A_IER,    32'h0,       "SPI-02 reset IER");
  swr_m(A_TXDATA, 32'hFFFF_FFA5, "SPI-02");
  swr_m(A_CFG,    32'hFFFF_FF5B, "SPI-02");
  swr_m(A_BAUD,   32'hFFFF_A5A5, "SPI-02");
  swr_m(A_IER,    32'hFFFF_FFFD, "SPI-02");
  check_regs_spi("SPI-02 sau khi ghi giá trị có bit rfu = 1");
  srd_chk(A_STAT, 32'h0000_0021, "SPI-02 STAT với CFG.rx_dis = 1");
  swr_m(A_IER, 32'h0, "SPI-02");
  spi_uart_setup(c, g_bi, "SPI-02");
  rx_one(8'hC6, c, b, "SPI-02");
  srd_chk(A_STAT,   32'h0000_0003, "SPI-02 STAT khi rx_done = 1");
  srd_chk(A_RXDATA, 32'h0000_00C6, "SPI-02 RXDATA");
  srd_chk(A_STAT,   32'h0000_0001, "SPI-02 STAT sau khi đọc RXDATA");
  check(vtt.rx_done === 1'b0, "SPI-02: chân rx_done = 0 sau khi đọc RXDATA qua SPI");
endtask

// SPI-03 — spec 11 (ví dụ): MOSI 80 00 00 00 00 41 00 ghi TXDATA = 0x41; MOSI 04 00 … đọc STAT.
// Tiêu chí đạt: MISO của lệnh ghi toàn 0; khung 0x41 8N1 ở 115 200 baud trên tx; MISO đọc STAT = 00 00 00 00 00 01 00.
task automatic t_spi_03();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [55:0] m;
  rx_frame_t f;
  bit ok;
  set_watchdog(5_000_000.0);
  tt_reset();
  if (g_bi != BAUD_I115200) swr_m(A_BAUD, {16'h0, BAUD_REG[g_bi]}, "SPI-03 BAUD");  // +BAUD_IDX
  spi.frame(8'h80, 32'h0000_0041, SPI_BITS, m);
  check_miso(m, 56'h0, '1, SPI_BITS, "SPI-03 ví dụ ghi TXDATA");
  rm.apply_write(ADDR_TXDATA, 4'hF, 32'h41);
  swr_m(A_CFG, 32'h03, "SPI-03 CFG 8N1");
  urx.configure(c, b);
  swr_m(A_CTRL, CTRL_START_TX, "SPI-03 start_tx");
  wait_uo_chk(3, 1'b1, 3.0 * frame_ns(c, b), "SPI-03 chân tx_done");
  get_frame(frame_ns(c, b), "SPI-03", ok, f);
  if (ok) check_frame(f, 8'h41, c, b, "SPI-03 khung trên tx");
  spi.frame(8'h04, 32'h0, SPI_BITS, m);
  check_miso(m, 56'h00_00_00_00_00_01_00, '1, SPI_BITS, "SPI-03 ví dụ đọc STAT");
endtask

// SPI-04 — spec 5.2 E1, 11: a = 7 … 15 (paddr 0x1C … 0x3C) đọc và ghi.
// Tiêu chí đạt: B6 = 0x01 (pslverr); đọc trả 0; thanh ghi không đổi.
task automatic t_spi_04();
  logic [31:0] d;
  set_watchdog(20_000_000.0);
  tt_reset();
  swr_m(A_TXDATA, 32'h5A, "SPI-04");
  swr_m(A_CFG, 32'h1B, "SPI-04");
  swr_m(A_BAUD, 32'h6051, "SPI-04");
  swr_m(A_IER, 32'h5, "SPI-04");
  for (int a = 7; a < 16; a++) begin
    srd(4'(a), d, ST_PSLVERR, $sformatf("SPI-04 đọc a=%0d", a));
    check_eq(d, 32'h0, $sformatf("SPI-04: đọc a=%0d (E1) trả 0", a));
    swr(4'(a), 32'hFFFF_FFFF, ST_PSLVERR, $sformatf("SPI-04 ghi a=%0d", a));
  end
  check_regs_spi("SPI-04 sau các lệnh E1");
endtask

// SPI-05 — spec 11: cmd[6:4] ≠ 000 (7 giá trị) với lệnh ghi IER, CTRL.start_tx, CFG và lệnh đọc RXDATA.
// Tiêu chí đạt: B6 = 0x02; MISO B0–B5 của lệnh ghi = 0; không có giao dịch APB: IER, CFG giữ nguyên, irq = 0, không phát
//   khung, rx_done không bị xoá.
task automatic t_spi_05();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [55:0] m;
  int nf;
  set_watchdog(20_000_000.0);
  tt_reset();
  swr_m(A_TXDATA, 32'h33, "SPI-05");
  for (int k = 1; k < 8; k++) begin
    string t = $sformatf("SPI-05 cmd[6:4]=%0d", k);
    spi.frame(spi_cmd(1'b1, A_IER, 3'(k)), 32'h7, SPI_BITS, m);
    check_miso(m, {48'h0, ST_CMDERR}, '1, SPI_BITS, {t, " ghi IER"});
    spi.frame(spi_cmd(1'b1, A_CFG, 3'(k)), 32'h7F, SPI_BITS, m);
    check_miso(m, {48'h0, ST_CMDERR}, '1, SPI_BITS, {t, " ghi CFG"});
    fork
      spi.frame(spi_cmd(1'b1, A_CTRL, 3'(k)), CTRL_START_TX, SPI_BITS, m);
      count_tx_falls(30_000.0, nf);
    join
    check_miso(m, {48'h0, ST_CMDERR}, '1, SPI_BITS, {t, " ghi CTRL.start_tx"});
    check(nf == 0 && vtt.tx_done === 1'b1, $sformatf("%s: lệnh start_tx có cmd_err đã phát khung (sườn xuống tx=%0d, tx_done=%b)", t, nf, vtt.tx_done));
    wait_clk(4);
    check(vtt.irq === 1'b0, {t, ": irq = 1, lệnh ghi IER có cmd_err đã có tác dụng"});
  end
  check_regs_spi("SPI-05 sau các lệnh ghi có cmd_err");
  spi_uart_setup(c, g_bi, "SPI-05");
  rx_one(8'h3C, c, b, "SPI-05");
  for (int k = 1; k < 8; k++) begin
    spi.frame(spi_cmd(1'b0, A_RXDATA, 3'(k)), 32'h0, SPI_BITS, m);
    check_miso(m, {48'h0, ST_CMDERR}, {16'hFFFF, 32'h0, 8'hFF}, SPI_BITS, $sformatf("SPI-05 đọc RXDATA cmd[6:4]=%0d", k));
    wait_clk(4);
    check(vtt.rx_done === 1'b1, $sformatf("SPI-05: lệnh đọc RXDATA có cmd[6:4]=%0d đã xoá rx_done", k));
  end
  srd_chk(A_RXDATA, 32'h3C, "SPI-05 RXDATA");
endtask

// SPI-06 — spec 5.2, 11: pslverr của lõi trả về B6: E2 (STAT, RXDATA), E5 (BAUD div_int = 0), E3 (TXDATA, start_tx khi
//   đang phát), E4 (CFG, BAUD khi đang phát và khi đang thu); lệnh hợp lệ xen giữa có B6 = 0.
// Tiêu chí đạt: B6 đúng từng lệnh; thanh ghi không đổi khi lỗi; khung đang phát và đang thu đúng.
task automatic t_spi_06();
  frame_cfg_t c = mk_cfg(8);
  int bi = BAUD_I2400;
  real b = bit_ns(BAUD_RATE[bi]);
  real fr = frame_ns(c, b);
  logic [31:0] s, r;
  rx_frame_t f;
  bit ok;
  set_watchdog(10.0 * fr);
  tt_reset();
  swr(A_STAT,   32'h0,        ST_PSLVERR, "SPI-06 E2 STAT");
  swr(A_RXDATA, 32'hFF,       ST_PSLVERR, "SPI-06 E2 RXDATA");
  swr(A_BAUD,   32'h0,        ST_PSLVERR, "SPI-06 E5 BAUD = 0");
  swr(A_BAUD,   32'h0000_F000, ST_PSLVERR, "SPI-06 E5 div_int = 0");
  check_regs_spi("SPI-06 sau E2, E5");
  spi_uart_setup(c, bi, "SPI-06");
  spi_tx_char(8'hA5, "SPI-06");
  rm.tx_done = 1'b0;
  check(vtt.tx_done === 1'b0, "SPI-06: chân tx_done = 0 sau start_tx");
  swr(A_TXDATA, 32'h11,          ST_PSLVERR, "SPI-06 E3 TXDATA khi đang phát");
  swr(A_CTRL,   CTRL_START_TX,   ST_PSLVERR, "SPI-06 E3 start_tx khi đang phát");
  swr(A_CFG,    32'h1B,          ST_PSLVERR, "SPI-06 E4 CFG khi đang phát");
  swr(A_BAUD,   32'h0000_900D,   ST_PSLVERR, "SPI-06 E4 BAUD khi đang phát");
  swr(A_IER,    32'h0,           ST_OK,      "SPI-06 IER khi đang phát");
  check_regs_spi("SPI-06 khi đang phát");
  wait_uo_chk(3, 1'b1, 2.0 * fr, "SPI-06 chân tx_done");
  rm.tx_done = 1'b1;
  get_frame(fr, "SPI-06", ok, f);
  if (ok) check_frame(f, 8'hA5, c, b, "SPI-06 khung trên tx");
  fork
    utx.send(8'h5A, c, b);
    begin
      real t_lim = $realtime + fr;
      s = 32'h0;
      while (s[ST_RX_BUSY] !== 1'b1 && $realtime < t_lim) srd_stat(s, "SPI-06 chờ rx_busy");
      check(s[ST_RX_BUSY] === 1'b1, "SPI-06: rx_busy = 1 khi đang thu");
      rm.rx_busy = 1'b1;
      swr(A_CFG,  32'h1B,        ST_PSLVERR, "SPI-06 E4 CFG khi đang thu");
      swr(A_BAUD, 32'h0000_900D, ST_PSLVERR, "SPI-06 E4 BAUD khi đang thu");
      swr(A_IER,  32'h0,         ST_OK,      "SPI-06 IER khi đang thu");
    end
  join
  rm.rx_busy = 1'b0;
  wait_uo_chk(4, 1'b1, 2.0 * b, "SPI-06 chân rx_done");
  srd(A_RXDATA, r, ST_OK, "SPI-06 RXDATA");
  check_eq(r, 32'h5A, "SPI-06: RXDATA");
  check_regs_spi("SPI-06 sau khi thu");
endtask

// SPI-07 — spec 11: thời điểm giao dịch đọc. rx_done = 1, đọc RXDATA: (1) huỷ sau 7 sườn lên → rx_done giữ 1; (2) huỷ
//   sau 8 sườn → rx_done = 0; (3) khung đầy đủ: chân rx_done xuống sau sườn lên thứ 8 và trước sườn lên thứ 16; MISO
//   B2–B5 = dữ liệu.
task automatic t_spi_07();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [55:0] m;
  real t_f = -1.0;
  set_watchdog(10_000_000.0);
  tt_reset();
  if (g_bi != BAUD_I115200) swr_m(A_BAUD, {16'h0, BAUD_REG[g_bi]}, "SPI-07 BAUD");  // +BAUD_IDX
  swr_m(A_CFG, 32'h03, "SPI-07");
  rx_one(8'h81, c, b, "SPI-07");
  spi.frame(spi_cmd(1'b0, A_RXDATA), 32'h0, 7, m);
  wait_clk(20);
  check(vtt.rx_done === 1'b1, "SPI-07: lệnh đọc RXDATA huỷ sau 7 sườn lên đã xoá rx_done (chưa đủ byte lệnh)");
  spi.frame(spi_cmd(1'b0, A_RXDATA), 32'h0, 8, m);
  wait_clk(20);
  check(vtt.rx_done === 1'b0, "SPI-07: lệnh đọc RXDATA huỷ sau 8 sườn lên không xoá rx_done (giao dịch đọc phải chạy sau sườn thứ 8)");
  rx_one(8'h7E, c, b, "SPI-07");
  fork
    begin
      @(negedge vtt.rx_done);
      t_f = $realtime;
    end
  join_none
  spi.frame(spi_cmd(1'b0, A_RXDATA), 32'h0, SPI_BITS, m);
  check_miso(m, {16'h0, 32'h7E, ST_OK}, '1, SPI_BITS, "SPI-07 đọc RXDATA đầy đủ");
  check(t_f > 0.0, "SPI-07: chân rx_done không xuống trong khung đọc RXDATA");
  if (t_f > 0.0)
    check(t_f > spi.t_rise[7] && t_f < spi.t_rise[15],
          $sformatf("SPI-07: rx_done xuống tại %.1f ns, phải sau sườn lên thứ 8 (%.1f ns) và trước sườn lên thứ 16 (%.1f ns)",
                    t_f, spi.t_rise[7], spi.t_rise[15]));
endtask

// SPI-08 — spec 11: thời điểm giao dịch ghi. IER = 0, tx_done = 1: ghi IER = tx_done_ie (irq lên khi lệnh có tác dụng):
//   (1) huỷ sau 47 sườn lên → không tác dụng; (2) huỷ sau 48 sườn → có tác dụng; (3) khung đầy đủ: irq lên sau sườn
//   lên thứ 48 và trước sườn lên thứ 56; B6 = 0.
task automatic t_spi_08();
  logic [55:0] m;
  real t_i = -1.0;
  set_watchdog(5_000_000.0);
  tt_reset();
  spi.frame(spi_cmd(1'b1, A_IER), IER_TX_DONE, 47, m);
  wait_clk(20);
  check(vtt.irq === 1'b0, "SPI-08: lệnh ghi IER huỷ sau 47 sườn lên đã có tác dụng");
  srd_chk(A_IER, 32'h0, "SPI-08 IER sau khung huỷ ở bit 47");
  spi.frame(spi_cmd(1'b1, A_IER), IER_TX_DONE, 48, m);
  wait_clk(20);
  check(vtt.irq === 1'b1, "SPI-08: lệnh ghi IER huỷ sau 48 sườn lên không có tác dụng");
  rm.apply_write(ADDR_IER, 4'hF, IER_TX_DONE);
  srd_chk(A_IER, IER_TX_DONE, "SPI-08 IER sau khung huỷ ở bit 48");
  swr_m(A_IER, 32'h0, "SPI-08");
  wait_clk(4);
  check(vtt.irq === 1'b0, "SPI-08: irq = 0 sau khi ghi IER = 0");
  fork
    begin
      @(posedge vtt.irq);
      t_i = $realtime;
    end
  join_none
  spi.frame(spi_cmd(1'b1, A_IER), IER_TX_DONE, SPI_BITS, m);
  check_miso(m, {48'h0, ST_OK}, '1, SPI_BITS, "SPI-08 ghi IER đầy đủ");
  check(t_i > 0.0, "SPI-08: irq không lên trong khung ghi IER");
  if (t_i > 0.0)
    check(t_i > spi.t_rise[47] && t_i < spi.t_rise[55],
          $sformatf("SPI-08: irq lên tại %.1f ns, phải sau sườn lên thứ 48 (%.1f ns) và trước sườn lên thứ 56 (%.1f ns)",
                    t_i, spi.t_rise[47], spi.t_rise[55]));
endtask

// SPI-09 — spec 11: lệnh ghi huỷ trước bit 48 (k = 1, 7, 8, 9, 16, 24, 40, 47) vào IER, BAUD, CFG, TXDATA.
// Tiêu chí đạt: không thanh ghi nào đổi; irq = 0; khung đầy đủ sau đó đúng.
task automatic t_spi_09();
  int ks [8] = '{1, 7, 8, 9, 16, 24, 40, 47};
  logic [55:0] m;
  set_watchdog(30_000_000.0);
  tt_reset();
  foreach (ks[i]) begin
    string t = $sformatf("SPI-09 huỷ sau %0d bit", ks[i]);
    spi.frame(spi_cmd(1'b1, A_IER),    32'h7,         ks[i], m);
    spi.frame(spi_cmd(1'b1, A_BAUD),   32'h0000_1234, ks[i], m);
    spi.frame(spi_cmd(1'b1, A_CFG),    32'h0000_005F, ks[i], m);
    spi.frame(spi_cmd(1'b1, A_TXDATA), 32'h0000_00EE, ks[i], m);
    wait_clk(4);
    check(vtt.irq === 1'b0, {t, ": irq = 1, lệnh ghi IER huỷ đã có tác dụng"});
    check(vuart.rts_n === 1'b0, {t, ": rts_n = 1, lệnh ghi CFG.rx_dis huỷ đã có tác dụng"});
    check_regs_spi(t);
  end
endtask

// SPI-10 — spec 11: lệnh ghi huỷ ở bit 48, 49, 52, 55 (đã qua sườn lên thứ 48) có tác dụng.
// Tiêu chí đạt: IER, BAUD, TXDATA đọc lại bằng giá trị mới.
task automatic t_spi_10();
  int ks [4] = '{48, 49, 52, 55};
  logic [55:0] m;
  set_watchdog(20_000_000.0);
  tt_reset();
  foreach (ks[i]) begin
    string t = $sformatf("SPI-10 huỷ sau %0d bit", ks[i]);
    logic [31:0] ier = 32'($urandom_range(1, 7));
    logic [31:0] bd  = {16'h0, 4'($urandom), 12'($urandom_range(1, 4095))};
    logic [31:0] txd = 32'($urandom_range(0, 255));
    spi.frame(spi_cmd(1'b1, A_IER), ier, ks[i], m);
    rm.apply_write(ADDR_IER, 4'hF, ier);
    spi.frame(spi_cmd(1'b1, A_BAUD), bd, ks[i], m);
    rm.apply_write(ADDR_BAUD, 4'hF, bd);
    spi.frame(spi_cmd(1'b1, A_TXDATA), txd, ks[i], m);
    rm.apply_write(ADDR_TXDATA, 4'hF, txd);
    check_miso(m, {48'h0, ST_OK}, '1, ks[i], t);
    check_regs_spi(t);
  end
endtask

// SPI-11 — spec 11: lệnh đọc RXDATA huỷ sau bit 8 (k = 8, 9, 12, 16, 24, 40, 55) vẫn có tác dụng phụ (xoá rx_done).
// Tiêu chí đạt: chân rx_done = 0, STAT.rx_done = 0; các bit MISO đã truyền khớp dữ liệu.
task automatic t_spi_11();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  int ks [7] = '{8, 9, 12, 16, 24, 40, 55};
  logic [55:0] m;
  logic [31:0] s;
  set_watchdog(20_000_000.0);
  tt_reset();
  if (g_bi != BAUD_I115200) swr_m(A_BAUD, {16'h0, BAUD_REG[g_bi]}, "SPI-11 BAUD");  // +BAUD_IDX
  swr_m(A_CFG, 32'h03, "SPI-11");
  foreach (ks[i]) begin
    logic [7:0] d = 8'($urandom);
    string t = $sformatf("SPI-11 đọc RXDATA huỷ sau %0d bit", ks[i]);
    rx_one(d, c, b, t);
    spi.frame(spi_cmd(1'b0, A_RXDATA), 32'h0, ks[i], m);
    check_miso(m, {16'h0, 24'h0, d, ST_OK}, '1, ks[i], t);
    wait_clk(20);
    check(vtt.rx_done === 1'b0, {t, ": chân rx_done = 1, lệnh đọc đã qua bit 8 phải xoá cờ"});
    srd_stat(s, t);
    check(s[ST_RX_DONE] === 1'b0, $sformatf("%s: STAT = 0x%02h, rx_done phải = 0", t, s[7:0]));
  end
endtask

// SPI-12 — spec 11: lệnh đọc RXDATA huỷ trước bit 8 (k = 1, 4, 7) không có giao dịch.
// Tiêu chí đạt: chân rx_done giữ 1; đọc đầy đủ sau đó trả đúng dữ liệu.
task automatic t_spi_12();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  int ks [3] = '{1, 4, 7};
  logic [55:0] m;
  set_watchdog(10_000_000.0);
  tt_reset();
  if (g_bi != BAUD_I115200) swr_m(A_BAUD, {16'h0, BAUD_REG[g_bi]}, "SPI-12 BAUD");  // +BAUD_IDX
  swr_m(A_CFG, 32'h03, "SPI-12");
  rx_one(8'h99, c, b, "SPI-12");
  foreach (ks[i]) begin
    spi.frame(spi_cmd(1'b0, A_RXDATA), 32'h0, ks[i], m);
    check_miso(m, 56'h0, '1, ks[i], $sformatf("SPI-12 huỷ sau %0d bit", ks[i]));
    wait_clk(20);
    check(vtt.rx_done === 1'b1, $sformatf("SPI-12: lệnh đọc RXDATA huỷ sau %0d bit đã xoá rx_done", ks[i]));
  end
  srd_chk(A_RXDATA, 32'h99, "SPI-12 RXDATA đọc đầy đủ");
  wait_clk(4);
  check(vtt.rx_done === 1'b0, "SPI-12: chân rx_done = 0 sau khi đọc đầy đủ");
endtask

// SPI-13 — spec 11: sau khung huỷ ở bit bất kỳ, bộ đếm bit về 0. 150 khung ngẫu nhiên, 60 % bị huỷ ở bit 1 … 55, mỗi khung
//   huỷ được theo sau bởi một lệnh đọc đầy đủ thanh ghi đó.
// Tiêu chí đạt: MISO mọi khung khớp kỳ vọng; giá trị đọc lại khớp mô hình (ghi có tác dụng khi và chỉ khi đã qua bit 48).
task automatic t_spi_13();
  set_watchdog(60_000_000.0);
  tt_reset();
  spi_random(150, 60, 10, 1'b1, "SPI-13");
  check_regs_spi("SPI-13 cuối");
endtask

// SPI-14 — spec 11: MISO = 0 khi cs_n = 1, kể cả khi cs_n lên giữa các bit dữ liệu bằng 1.
// Nội dung kiểm: BAUD = 0xFFFF; đọc BAUD huỷ ở bit 33 … 48 (B4, B5 = 0xFF: MISO đang bằng 1 khi cs_n lên).
// Tiêu chí đạt: assertion ap_miso_idle, ap_miso_idle_at_cs_rise; MISO = 0 trong khoảng nghỉ; các bit đã truyền đúng.
task automatic t_spi_14();
  logic [55:0] m;
  set_watchdog(20_000_000.0);
  tt_reset();
  swr_m(A_BAUD, 32'h0000_FFFF, "SPI-14");
  swr_m(A_IER,  32'h7, "SPI-14");
  for (int k = 33; k <= 48; k++) begin
    spi.frame(spi_cmd(1'b0, A_BAUD), 32'h0, k, m);
    check_miso(m, {16'h0, 32'h0000_FFFF, 8'h00}, '1, k, $sformatf("SPI-14 huỷ sau %0d bit", k));
    check(vtt.miso === 1'b0, $sformatf("SPI-14: MISO = %b khi cs_n = 1 sau khung huỷ ở bit %0d", vtt.miso, k));
  end
  srd_chk(A_BAUD, 32'h0000_FFFF, "SPI-14 BAUD");
endtask

// SPI-15 — spec 11 (mode 0): MISO đổi ở sườn xuống, ổn định trong nửa chu kỳ SCLK cao; ở f_SCLK = f_pclk/10 và SCLK
//   chậm (nửa chu kỳ 1 µs, 3 µs). Dữ liệu bit xen kẽ (TXDATA = 0x55, BAUD = 0x5AAA, IER = 0x5).
// Tiêu chí đạt: assertion ap_miso_stable_sclk_high không vi phạm; dữ liệu đọc đúng.
task automatic t_spi_15();
  real hs [3] = '{200.0, 1000.0, 3000.0};
  set_watchdog(40_000_000.0);
  tt_reset();
  swr_m(A_TXDATA, 32'h55, "SPI-15");
  swr_m(A_BAUD, 32'h5AAA, "SPI-15");
  swr_m(A_IER, 32'h5, "SPI-15");
  foreach (hs[i]) begin
    spi.half_ns = hs[i];
    spi.lead_ns = hs[i];
    spi.lag_ns  = hs[i];
    check_regs_spi($sformatf("SPI-15 nửa chu kỳ %.0f ns", hs[i]));
  end
endtask

// SPI-16 — spec 11: f_SCLK = f_pclk/10 với lệch pha SCLK so với pclk 0 … 39 ns (bước 1 ns).
// Tiêu chí đạt: mọi khung ghi, đọc đúng.
task automatic t_spi_16();
  set_watchdog(60_000_000.0);
  tt_reset();
  spi.rand_phase = 1'b0;
  for (int ph = 0; ph < 40; ph++) begin
    string t = $sformatf("SPI-16 lệch pha %0d ns", ph);
    logic [31:0] bd = {16'h0, 4'($urandom), 12'($urandom_range(1, 4095))};
    spi.phase_ns = real'(ph);
    swr_m(A_IER, 32'($urandom_range(0, 7)), t);
    swr_m(A_BAUD, bd, t);
    srd_chk(A_IER, rm.exp_read(ADDR_IER), t);
    srd_chk(A_BAUD, rm.exp_read(ADDR_BAUD), t);
  end
endtask

// SPI-17 — spec 11: SCLK chậm và không đều: nửa chu kỳ 200 … 1 200 ns ngẫu nhiên từng nửa; 120 khung ngẫu nhiên.
task automatic t_spi_17();
  set_watchdog(400_000_000.0);
  tt_reset();
  spi.jitter_ns = 1000;
  spi_random(120, 0, 5, 1'b0, "SPI-17");
  check_regs_spi("SPI-17 cuối");
endtask

// SPI-18 — spec 11: SCLK và MOSI đổi khi cs_n = 1 (một khung "ghi IER = 7" và một khung "ghi CFG = 0x40" được lái
//   với cs_n = 1, rồi 200 sườn ngẫu nhiên).
// Tiêu chí đạt: không có giao dịch: irq = 0, rts_n = 0, IER = CFG = 0; khung bình thường sau đó đúng.
task automatic t_spi_18();
  logic [55:0] w [2];
  set_watchdog(10_000_000.0);
  tt_reset();
  w[0] = {spi_cmd(1'b1, A_IER), 8'h00, 32'h7, 8'h00};
  w[1] = {spi_cmd(1'b1, A_CFG), 8'h00, 32'h40, 8'h00};
  spi.lock.get();
  foreach (w[j]) begin
    for (int i = 55; i >= 0; i--) begin
      vtt.mosi = w[j][i];
      #(200.0);
      vtt.sclk = 1'b1;
      #(200.0);
      vtt.sclk = 1'b0;
    end
  end
  for (int i = 0; i < 200; i++) begin
    vtt.mosi = 1'($urandom);
    #(real'($urandom_range(100, 400)));
    vtt.sclk = ~vtt.sclk;
  end
  vtt.sclk = 1'b0;
  vtt.mosi = 1'b0;
  #(400.0);
  spi.lock.put();
  wait_clk(4);
  check(vtt.irq === 1'b0, "SPI-18: irq = 1, SCLK khi cs_n = 1 đã tạo lệnh ghi IER");
  check(vuart.rts_n === 1'b0, "SPI-18: rts_n = 1, SCLK khi cs_n = 1 đã tạo lệnh ghi CFG");
  check_regs_spi("SPI-18 sau SCLK khi cs_n = 1");
  swr_m(A_IER, 32'h2, "SPI-18 khung bình thường");
  srd_chk(A_IER, 32'h2, "SPI-18 khung bình thường");
endtask

// SPI-19 — spec 11: 300 khung liền nhau, cs_n nghỉ 200 … 600 ns giữa các khung (5 … 15 chu kỳ pclk), cs_n xuống → sườn
//   lên đầu tiên 200 ns, f_SCLK = f_pclk/10.
task automatic t_spi_19();
  set_watchdog(60_000_000.0);
  tt_reset();
  for (int i = 0; i < 300; i++) begin
    spi.gap_ns = real'($urandom_range(200, 600));
    spi_random(1, 0, 5, 1'b0, $sformatf("SPI-19 nghỉ %.0f ns", spi.gap_ns));
  end
  spi.gap_ns = 400.0;
  check_regs_spi("SPI-19 cuối");
endtask

// SPI-20 — spec 11 ("khung cố định 56 bit … trong một lần spi_cs_n = 0"): 136 sườn SCLK trong một lần cs_n = 0; 56 bit
//   đầu là lệnh ghi IER = tx_done_ie, 80 bit thừa là 10 byte lệnh "đọc RXDATA" liên tiếp khi rx_done = 1 (vượt điểm tràn
//   của bộ đếm bit 6 bit ở sườn thứ 64).
// Tiêu chí đạt: lệnh ghi có tác dụng (irq = 1, IER = 1); bit thừa không tạo giao dịch thứ hai (rx_done giữ 1).
task automatic t_spi_20();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [55:0] w = {spi_cmd(1'b1, A_IER), 8'h00, IER_TX_DONE, 8'h00};
  logic [7:0]  x = spi_cmd(1'b0, A_RXDATA);
  bit q [$];
  bit r [$];
  set_watchdog(10_000_000.0);
  tt_reset();
  if (g_bi != BAUD_I115200) swr_m(A_BAUD, {16'h0, BAUD_REG[g_bi]}, "SPI-20 BAUD");  // +BAUD_IDX
  swr_m(A_CFG, 32'h03, "SPI-20");
  rx_one(8'h6B, c, b, "SPI-20");
  for (int i = 55; i >= 0; i--) q.push_back(w[i]);
  repeat (10) for (int i = 7; i >= 0; i--) q.push_back(x[i]);
  spi.xfer_bits(q, q.size(), r);
  wait_clk(20);
  check(vtt.irq === 1'b1, "SPI-20: lệnh ghi IER trong 56 bit đầu không có tác dụng");
  check(vtt.rx_done === 1'b1, "SPI-20: bit thừa sau bit 56 đã tạo lệnh đọc RXDATA (xoá rx_done)");
  rm.apply_write(ADDR_IER, 4'hF, IER_TX_DONE);
  srd_chk(A_IER, IER_TX_DONE, "SPI-20 IER");
  srd_chk(A_RXDATA, 32'h6B, "SPI-20 RXDATA");
endtask

// SPI-21 — spec 2: rst_n = 0 giữa khung SPI (sau 30 sườn lên của lệnh ghi IER = 7), master không biết và chạy hết 56 bit.
// Tiêu chí đạt: sau reset thanh ghi về reset (không lệnh ghi nào đủ 48 bit sau reset); irq = 0; khung sau đó đúng.
task automatic t_spi_21();
  logic [55:0] m;
  set_watchdog(10_000_000.0);
  tt_reset();
  swr_m(A_BAUD, 32'h6051, "SPI-21");
  spi.t_rise.delete();
  fork
    spi.frame(spi_cmd(1'b1, A_IER), 32'h7, SPI_BITS, m);
    begin
      while (spi.t_rise.size() < 30) #(20.0);
      #(97.0);
      vtt.rst_n = 1'b0;
      repeat (5) @(posedge vtt.clk);
      @(negedge vtt.clk);
      vtt.rst_n = 1'b1;
    end
  join
  rm.reset();
  wait_clk(4);
  check(vtt.irq === 1'b0, "SPI-21: irq = 1 sau reset giữa khung (lệnh ghi IER không được có tác dụng)");
  srd_chk(A_STAT, STAT_RESET, "SPI-21 STAT sau reset");
  check_regs_spi("SPI-21 sau reset giữa khung");
  swr_m(A_IER, 32'h4, "SPI-21 sau reset");
  srd_chk(A_IER, 32'h4, "SPI-21 sau reset");
endtask

// SPI-22 — spec 6.5, 11: soft_rst qua SPI khi đang phát (2 400 baud, sau 3,5 bit), rồi soft_rst + start_tx khi rảnh.
// Tiêu chí đạt: B6 = 0x00; chân tx = 1, tx_done = 1, irq = 0; không còn khung trên tx; thanh ghi về reset; cầu SPI vẫn
//   ghi, đọc được.
task automatic t_spi_22();
  frame_cfg_t c = mk_cfg(8);
  int bi = BAUD_I2400;
  real b = bit_ns(BAUD_RATE[bi]);
  real fr = frame_ns(c, b);
  int nf;
  set_watchdog(10.0 * fr);
  tt_reset();
  spi_uart_setup(c, bi, "SPI-22");
  swr_m(A_IER, 32'h7, "SPI-22");
  spi_tx_char(8'h0F, "SPI-22");
  #(3.5 * b);
  swr(A_CTRL, CTRL_SOFT_RST, ST_OK, "SPI-22 soft_rst khi đang phát");
  rm.reset();
  wait_clk(3);
  check(vuart.tx === 1'b1 && vtt.tx_done === 1'b1 && vtt.irq === 1'b0,
        $sformatf("SPI-22: sau soft_rst tx = %b, tx_done = %b, irq = %b; kỳ vọng 1, 1, 0", vuart.tx, vtt.tx_done, vtt.irq));
  count_tx_falls(1.5 * fr, nf);
  check(nf == 0, $sformatf("SPI-22: %0d sườn xuống trên tx sau soft_rst", nf));
  urx.flush();
  srd_chk(A_STAT, STAT_RESET, "SPI-22 STAT");
  check_regs_spi("SPI-22 sau soft_rst");
  swr_m(A_TXDATA, 32'h55, "SPI-22");
  swr(A_CTRL, CTRL_SOFT_RST | CTRL_START_TX, ST_OK, "SPI-22 soft_rst + start_tx khi rảnh");
  rm.reset();
  count_tx_falls(2.0 * frame_ns(mk_cfg(5), bit_ns(BAUD_RATE[BAUD_I115200])), nf);  // BAUD đã về reset 0x900D
  check(nf == 0, $sformatf("SPI-22: %0d sườn xuống trên tx sau soft_rst + start_tx", nf));
  swr_m(A_IER, 32'h3, "SPI-22 sau soft_rst");
  srd_chk(A_IER, 32'h3, "SPI-22 sau soft_rst");
endtask

// So chân trạng thái của wrapper với STAT vừa đọc qua SPI và IER của mô hình (spec 2, 6.4, 7)
task automatic pins_vs_stat(string tag);
  logic [31:0] s;
  logic [2:0] ie;
  bit exp_irq;
  srd_stat(s, tag);
  ie = rm.ier[2:0];
  exp_irq = (ie[0] & s[ST_TX_DONE]) | (ie[1] & s[ST_RX_DONE]) |
            (ie[2] & (s[ST_PARITY_ERR] | s[ST_FRAME_ERR] | s[ST_OVERRUN]));
  check(vtt.tx_done === s[ST_TX_DONE],       $sformatf("%s: chân tx_done = %b, STAT.tx_done = %b", tag, vtt.tx_done, s[ST_TX_DONE]));
  check(vtt.rx_done === s[ST_RX_DONE],       $sformatf("%s: chân rx_done = %b, STAT.rx_done = %b", tag, vtt.rx_done, s[ST_RX_DONE]));
  check(vtt.parity_err === s[ST_PARITY_ERR], $sformatf("%s: chân parity_err = %b, STAT.parity_err = %b", tag, vtt.parity_err, s[ST_PARITY_ERR]));
  check(vtt.irq === exp_irq,                 $sformatf("%s: chân irq = %b, kỳ vọng %b (IER = %b, STAT = 0x%02h)", tag, vtt.irq, exp_irq, ie, s[7:0]));
  check(vuart.rts_n === (s[ST_RX_DIS] | s[ST_RX_DONE]),
        $sformatf("%s: chân rts_n = %b, kỳ vọng rx_dis | rx_done = %b", tag, vuart.rts_n, s[ST_RX_DIS] | s[ST_RX_DONE]));
endtask

// SPI-23 — spec 2: chân uo_out[3..6] và rts_n khớp STAT, IER ở các trạng thái: rảnh; đang phát; phát xong; rx_done; sai
//   parity (err_ie); frame_err; overrun; rx_dis = 1.
task automatic t_spi_23();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b2400 = bit_ns(BAUD_RATE[BAUD_I2400]);
  real b = bit_ns(BAUD_RATE[g_bi]);
  logic [31:0] r;
  set_watchdog(40_000_000.0);
  tt_reset();
  pins_vs_stat("SPI-23 rảnh sau reset");
  swr_m(A_IER, IER_TX_DONE, "SPI-23");
  pins_vs_stat("SPI-23 rảnh, IER = tx_done_ie");
  spi_uart_setup(c, BAUD_I2400, "SPI-23");
  spi_tx_char(8'h3A, "SPI-23");
  pins_vs_stat("SPI-23 đang phát");
  wait_uo_chk(3, 1'b1, 3.0 * frame_ns(c, b2400), "SPI-23 chân tx_done");
  pins_vs_stat("SPI-23 phát xong");
  urx.flush();
  spi_uart_setup(c, g_bi, "SPI-23");
  swr_m(A_IER, IER_RX_DONE, "SPI-23");
  rx_one(8'h5C, c, b, "SPI-23");
  pins_vs_stat("SPI-23 rx_done, rx_done_ie");
  srd(A_RXDATA, r, ST_OK, "SPI-23");
  pins_vs_stat("SPI-23 sau đọc RXDATA");
  swr_m(A_IER, IER_ERR, "SPI-23");
  utx.send(8'h5D, c, b, 1'b1);
  wait_uo_chk(4, 1'b1, 2.0 * b, "SPI-23 sai parity");
  pins_vs_stat("SPI-23 parity_err, err_ie");
  srd(A_RXDATA, r, ST_OK, "SPI-23");
  utx.send(8'h5E, c, b, 1'b0, 1'b1);
  wait_uo_chk(4, 1'b1, 2.0 * b, "SPI-23 stop = 0");
  #(b);
  pins_vs_stat("SPI-23 frame_err, err_ie");
  srd(A_RXDATA, r, ST_OK, "SPI-23");
  utx.send(8'h01, c, b);
  utx.send(8'h02, c, b);
  #(b);
  pins_vs_stat("SPI-23 overrun, err_ie");
  srd(A_RXDATA, r, ST_OK, "SPI-23");
  pins_vs_stat("SPI-23 sau đọc RXDATA (overrun)");
  swr_m(A_CFG, cfg_word(mk_cfg(8, 0, 1, 1, 1'b0, 1'b1)), "SPI-23 rx_dis");
  pins_vs_stat("SPI-23 rx_dis = 1");
endtask

// SPI-24 — spec 10: luồng RP2040 → SPI → APB → UART: cấu hình BAUD, CFG (8E1, 115 200), IER qua SPI; song song phát
//   24 ký tự (chờ chân tx_done) và nhận 24 ký tự (bên ngoài tuân rts_n, CPU đọc theo chân irq: STAT rồi RXDATA); khung
//   RX thứ 7 sai parity, thứ 15 sai stop bit.
// Tiêu chí đạt: khung trên tx đúng; scoreboard RX khớp (dữ liệu, parity_err, frame_err); irq về 0 sau mỗi lần đọc RXDATA.
task automatic t_spi_24();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[g_bi]);
  real fr = frame_ns(c, b);
  set_watchdog(200.0 * fr);
  tt_reset();
  spi_uart_setup(c, g_bi, "SPI-24");
  swr_m(A_IER, IER_RX_DONE | IER_ERR, "SPI-24");
  fork
    begin : tx_thread
      for (int i = 0; i < 24; i++) begin
        logic [7:0] d = 8'($urandom);
        string t = $sformatf("SPI-24 TX %0d", i);
        rx_frame_t f;
        bit ok;
        spi_tx_char(d, t);
        wait_uo_chk(3, 1'b1, 3.0 * fr, t);
        get_frame(fr, t, ok, f);
        if (ok) check_frame(f, d, c, b, t);
      end
    end
    begin : rx_thread
      for (int i = 0; i < 24; i++) begin
        logic [7:0] d = 8'($urandom);
        logic [31:0] s, r;
        bit ip = (i == 7), is1 = (i == 15);
        string t = $sformatf("SPI-24 RX %0d", i);
        sb.expect_frame(d, ip, is1, 1'b0, t);
        wait (vuart.rts_n === 1'b0);
        utx.send(d, c, b, ip, is1, 1'b0, 1.0);
        wait_uo_chk(6, 1'b1, fr, {t, " chân irq"});
        srd_stat(s, t);
        srd(A_RXDATA, r, ST_OK, t);
        sb.check_rx(r, s);
        wait_clk(3);
        check(vtt.irq === 1'b0, {t, ": irq = 1 sau khi đọc RXDATA qua SPI"});
      end
    end
  join
endtask

// SPI-25 — spec 11: 1 000 khung ngẫu nhiên (a ∈ 0 … 15, đọc/ghi, 10 % cmd_err, 15 % huỷ ở bit ngẫu nhiên).
// Tiêu chí đạt: MISO mọi khung khớp mô hình ở mọi bit đã truyền; thanh ghi khớp mô hình ở cuối.
task automatic t_spi_25();
  set_watchdog(200_000_000.0);
  tt_reset();
  spi_random(1000, 15, 10, 1'b0, "SPI-25");
  check_regs_spi("SPI-25 cuối");
endtask
