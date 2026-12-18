// tests_spi_pkg — tiện ích dùng chung cho test của cầu SPI → APB qua chân wrapper tt_um_hust_apb_uart (spec mục 2, 11),
// thân test (spi/t_spi.sv), bảng mã test → task, run(): đọc +TEST, +SEED, tạo tác nhân, chạy test dưới watchdog rồi gọi
// tb_pkg::report(). Cùng cách tổ chức với tests_pkg của khung công khai; mô hình thanh ghi dùng lại RegModel (lệnh ghi
// qua SPI luôn có pstrb = 4'hF, paddr = {a[3:0], 2'b00}).
`timescale 1ns/1ps
package tests_spi_pkg;
  import tb_pkg::*;
  import reg_model_pkg::*;
  import uart_ext_tx_pkg::*;
  import uart_ext_rx_pkg::*;
  import scoreboard_pkg::*;
  import spi_master_pkg::*;

  SpiMaster  spi;
  RegModel   rm;
  UartExtTx  utx;
  UartExtRx  urx;
  Scoreboard sb;
  // Tốc độ cho các test "danh định" (mặc định 115 200). Đổi khi chạy: +BAUD_IDX=<0..9> (chỉ số vào BAUD_RATE).
  int        g_bi = BAUD_I115200;
  virtual tt_if   vtt;
  virtual uart_if vuart;

  localparam real POLL_NS = 200.0;

  // Byte trạng thái B6 = {6'b0, cmd_err, pslverr}
  localparam logic [7:0] ST_OK      = 8'h00;
  localparam logic [7:0] ST_PSLVERR = 8'h01;
  localparam logic [7:0] ST_CMDERR  = 8'h02;

  // Chỉ số thanh ghi a[3:0] (spec 11: paddr = {a, 2'b00})
  localparam logic [3:0] A_TXDATA = 4'd0, A_RXDATA = 4'd1, A_CFG = 4'd2, A_CTRL = 4'd3,
                         A_STAT = 4'd4, A_BAUD = 4'd5, A_IER = 4'd6;

  function automatic logic [11:0] spi_addr(logic [3:0] a);
    return {6'b0, a, 2'b00};
  endfunction

  // ----- Reset và chờ -----
  task automatic wait_clk(int n);
    repeat (n) @(posedge vtt.clk);
    #1;
  endtask

  // Reset không đồng bộ qua chân rst_n, thả ở sườn xuống clk; mọi chân SPI ở mức nghỉ
  task automatic tt_reset(int cycles = 3);
    vtt.rst_n = 1'b0;
    vtt.cs_n  = 1'b1;
    vtt.sclk  = 1'b0;
    vtt.mosi  = 1'b0;
    repeat (cycles) @(posedge vtt.clk);
    @(negedge vtt.clk);
    vtt.rst_n = 1'b1;
    rm.reset();
    urx.flush();
    sb.q.delete();
    wait_clk(2);
  endtask

  // Chờ chân uo_out[bitpos] bằng val, ok = 0 khi quá timeout
  task automatic wait_uo(input int bitpos, input bit val, input real timeout_ns, output bit ok);
    real t_lim = $realtime + timeout_ns;
    while (vtt.uo_out[bitpos] !== val && $realtime < t_lim) @(posedge vtt.clk);
    ok = (vtt.uo_out[bitpos] === val);
  endtask

  task automatic wait_uo_chk(input int bitpos, input bit val, input real timeout_ns, input string tag);
    bit ok;
    wait_uo(bitpos, val, timeout_ns, ok);
    check(ok, $sformatf("%s: uo_out[%0d] không về %b trong %.0f ns", tag, bitpos, val, timeout_ns));
  endtask

  // ----- Kiểm MISO -----
  // So bit i (0 = bit đầu trên dây, tức got[55 − i]) với exp cho mọi i < nbits mà mask bit tương ứng = 1
  function automatic void check_miso(logic [55:0] got, logic [55:0] exp, logic [55:0] mask, int nbits, string tag);
    int nbad = 0;
    int first = -1;
    for (int i = 0; i < nbits && i < SPI_BITS; i++) begin
      if (mask[55 - i] && got[55 - i] !== exp[55 - i]) begin
        nbad++;
        if (first < 0) first = i;
      end
    end
    n_checks++;
    if (nbad != 0)
      err($sformatf("%s: MISO sai %0d bit (bit đầu tiên sai: %0d) trong %0d bit đã truyền; MISO=%014h, kỳ vọng=%014h, mặt nạ=%014h",
                    tag, nbad, first, (nbits < SPI_BITS) ? nbits : SPI_BITS, got, exp, mask));
  endfunction

  // ----- Truy cập thanh ghi qua SPI -----
  // Ghi đầy đủ 56 bit: MISO B0–B5 = 0, B6 = exp_st; khi exp_st = ST_OK cập nhật mô hình
  task automatic swr(input logic [3:0] a, input logic [31:0] data, input logic [7:0] exp_st, input string tag);
    logic [55:0] m;
    spi.frame(spi_cmd(1'b1, a), data, SPI_BITS, m);
    check_miso(m, {48'h0, exp_st}, '1, SPI_BITS, $sformatf("%s (ghi a=%0d data=0x%08h)", tag, a, data));
    if (exp_st == ST_OK) rm.apply_write(spi_addr(a), 4'hF, data);
  endtask

  // Ghi với B6 dự đoán bằng RegModel (pstrb = 4'hF)
  task automatic swr_m(input logic [3:0] a, input logic [31:0] data, input string tag);
    int e = rm.predict_err(spi_addr(a), 1'b1, 4'hF, data);
    swr(a, data, (e != E_NONE) ? ST_PSLVERR : ST_OK, tag);
  endtask

  // Đọc đầy đủ 56 bit: MISO B0, B1 = 0, B6 = exp_st; data = B2–B5
  task automatic srd(input logic [3:0] a, output logic [31:0] data, input logic [7:0] exp_st, input string tag);
    logic [55:0] m;
    spi.frame(spi_cmd(1'b0, a), 32'h0, SPI_BITS, m);
    data = m[39:8];
    check_miso(m, {48'h0, exp_st}, {16'hFFFF, 32'h0, 8'hFF}, SPI_BITS, $sformatf("%s (đọc a=%0d)", tag, a));
  endtask

  // Đọc và so với giá trị kỳ vọng; B6 dự đoán: E1 khi a > 6
  task automatic srd_chk(input logic [3:0] a, input logic [31:0] exp, input string tag);
    logic [31:0] d;
    int e = rm.predict_err(spi_addr(a), 1'b0, 4'h0, 32'h0);
    srd(a, d, (e != E_NONE) ? ST_PSLVERR : ST_OK, tag);
    check_eq(d, exp, $sformatf("%s: đọc a=%0d qua SPI", tag, a));
  endtask

  task automatic srd_stat(output logic [31:0] s, input string tag);
    srd(A_STAT, s, ST_OK, tag);
  endtask

  // Đọc 5 thanh ghi TXDATA, CFG, CTRL, BAUD, IER qua SPI, so với mô hình
  task automatic check_regs_spi(string tag);
    srd_chk(A_TXDATA, rm.exp_read(ADDR_TXDATA), {tag, ": TXDATA"});
    srd_chk(A_CFG,    rm.exp_read(ADDR_CFG),    {tag, ": CFG"});
    srd_chk(A_CTRL,   32'h0,                    {tag, ": CTRL"});
    srd_chk(A_BAUD,   rm.exp_read(ADDR_BAUD),   {tag, ": BAUD"});
    srd_chk(A_IER,    rm.exp_read(ADDR_IER),    {tag, ": IER"});
  endtask

  task automatic spi_uart_setup(frame_cfg_t c, int baud_idx, string tag = "setup");
    swr_m(A_BAUD, {16'h0, BAUD_REG[baud_idx]}, {tag, " BAUD"});
    swr_m(A_CFG, cfg_word(c), {tag, " CFG"});
    urx.configure(c, bit_ns(BAUD_RATE[baud_idx]));
  endtask

  task automatic spi_tx_char(logic [7:0] d, string tag = "tx");
    swr_m(A_TXDATA, {24'h0, d}, {tag, " TXDATA"});
    swr_m(A_CTRL, CTRL_START_TX, {tag, " CTRL.start_tx"});
  endtask

  // ----- Phía UART (như tests_pkg) -----
  function automatic real frame_ns(frame_cfg_t c, real b);
    return real'(frame_bits(c)) * b;
  endfunction

  task automatic get_frame(input real timeout_ns, input string tag, output bit ok, output rx_frame_t f);
    real t_lim = $realtime + timeout_ns;
    while (urx.pending() == 0 && $realtime < t_lim) #(POLL_NS);
    if (urx.pending() > 0) begin
      f  = urx.frames.pop_front();
      ok = 1'b1;
    end else begin
      ok = 1'b0;
      err({tag, ": không thu được khung trên tx trong thời hạn"});
    end
  endtask

  function automatic void check_frame(rx_frame_t f, logic [7:0] exp, frame_cfg_t c, real b, string tag);
    real dev = (f.bit_avg - b) / b;
    real tol = 0.01 + ((f.k_last > 0) ? T_PCLK_NS / (real'(f.k_last) * b) : 0.0);
    check(f.start_ok, {tag, ": start bit không giữ 0 ở giữa bit"});
    check_eq({24'h0, f.data}, {24'h0, data_mask(c, exp)}, {tag, ": dữ liệu trên tx"});
    check(f.par_ok,  {tag, ": bit parity sai"});
    check(f.stop_ok, {tag, ": stop bit bằng 0"});
    check(f.k_last > 0 && dev >= -tol && dev <= tol,
          $sformatf("%s: độ rộng bit trung bình %.1f ns, danh định %.1f ns, lệch %.2f %%", tag, f.bit_avg, b, 100.0 * dev));
  endfunction

  task automatic count_tx_falls(real ns, output int n);
    n = 0;
    fork
      begin
        forever begin
          @(negedge vuart.tx);
          n++;
        end
      end
      #(ns);
    join_any
    disable fork;
  endtask

  // ----- Thân test -----
  `include "spi/t_spi.sv"
  `include "spi/t_meas.sv"

  task automatic run_test(input string name, output bit found);
    found = 1'b1;
    case (name)
      "MEAS-BAUD": t_meas_baud();
      "MEAS-PWR": t_meas_pwr(1'b0);
      "MEAS-IDLE": t_meas_pwr(1'b1);
      "SPI-01": t_spi_01();
      "SPI-02": t_spi_02();
      "SPI-03": t_spi_03();
      "SPI-04": t_spi_04();
      "SPI-05": t_spi_05();
      "SPI-06": t_spi_06();
      "SPI-07": t_spi_07();
      "SPI-08": t_spi_08();
      "SPI-09": t_spi_09();
      "SPI-10": t_spi_10();
      "SPI-11": t_spi_11();
      "SPI-12": t_spi_12();
      "SPI-13": t_spi_13();
      "SPI-14": t_spi_14();
      "SPI-15": t_spi_15();
      "SPI-16": t_spi_16();
      "SPI-17": t_spi_17();
      "SPI-18": t_spi_18();
      "SPI-19": t_spi_19();
      "SPI-20": t_spi_20();
      "SPI-21": t_spi_21();
      "SPI-22": t_spi_22();
      "SPI-23": t_spi_23();
      "SPI-24": t_spi_24();
      "SPI-25": t_spi_25();
      default: found = 1'b0;
    endcase
  endtask

  task automatic watchdog();
    real dt;
    forever begin
      dt = deadline_ns - $realtime;
      if (dt < 1.0) break;
      #(dt);
    end
    err($sformatf("watchdog: test không kết thúc sau %.0f ns", deadline_ns));
  endtask

  task automatic run(virtual tt_if vt, virtual uart_if vu);
    string name;
    int s;
    int fd;
    bit found;
    if (!$value$plusargs("TEST=%s", name)) name = "SPI-01";
    if (!$value$plusargs("SEED=%d", s)) s = 1;
    seed      = s;
    if ($value$plusargs("BAUD_IDX=%d", g_bi)) begin
      if (g_bi < 0 || g_bi >= BAUD_N) $fatal(1, "BAUD_IDX=%0d ngoài 0..%0d", g_bi, BAUD_N - 1);
      $display("BAUD_IDX %0d: test danh định chạy ở %0d baud", g_bi, BAUD_RATE[g_bi]);
    end
    test_name = name;
    $timeformat(-9, 1, " ns", 12);
    $display("SEED %0d TEST %s", seed, name);
    fd = $fopen("sim.status", "w");
    if (fd != 0) begin
      $fdisplay(fd, "2");
      $fclose(fd);
    end
    process::self().srandom(seed);
    vtt   = vt;
    vuart = vu;
    spi   = new(vt);
    rm    = new();
    utx   = new(vu);
    urx   = new(vu);
    sb    = new();
    fork
      urx.run();
    join_none
    fork
      begin
        run_test(name, found);
        if (!found) err($sformatf("mã test không tồn tại: %s", name));
      end
      watchdog();
    join_any
    disable fork;
    report();
  endtask

endpackage
