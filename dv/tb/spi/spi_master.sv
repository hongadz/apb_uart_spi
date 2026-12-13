// spi_master — class SpiMaster: SPI master mode 0 (CPOL = 0, CPHA = 0), MSB trước, đóng vai RP2040 (spec mục 11).
// Master đổi MOSI ở sườn xuống SCLK (bit đầu đặt ngay khi cs_n xuống), lấy mẫu MISO ở sườn lên. Mặc định f_SCLK =
// f_pclk/10 (nửa chu kỳ 200 ns), là giới hạn trên của đặc tả. Một khung đầy đủ dài 56 bit; xfer_bits với số bit khác 56
// dùng để huỷ khung (cs_n lên sớm) hoặc để gửi thừa sườn SCLK. Mọi task dùng chung một semaphore (nhiều luồng của test).
`timescale 1ns/1ps
package spi_master_pkg;
  import tb_pkg::*;

  localparam int SPI_BITS = 56;

  // Byte lệnh B0 = {rw, cmd[6:4], a[3:0]} (spec 11): rw = 1 ghi, 0 đọc; cmd[6:4] phải bằng 000
  function automatic logic [7:0] spi_cmd(bit rw, logic [3:0] a, logic [2:0] mid = 3'b000);
    return {rw, mid, a};
  endfunction

  class SpiMaster;
    virtual tt_if vif;
    real half_ns    = 200.0;  // nửa chu kỳ SCLK (≥ 5 chu kỳ pclk theo f_SCLK ≤ f_pclk/10)
    int  jitter_ns  = 0;      // cộng ngẫu nhiên 0 … jitter_ns vào mỗi nửa chu kỳ
    real lead_ns    = 200.0;  // cs_n xuống → sườn lên SCLK đầu tiên
    real lag_ns     = 200.0;  // sườn xuống SCLK cuối → cs_n lên
    real gap_ns     = 400.0;  // cs_n giữ 1 sau mỗi khung
    bit  rand_phase = 1'b1;   // lệch pha ngẫu nhiên 0 … 39 ns so với pclk trước mỗi khung
    real phase_ns   = -1.0;   // ≥ 0: lệch pha cố định thay cho rand_phase
    realtime t_rise [$];      // thời điểm các sườn lên SCLK của khung gần nhất (chỉ số 0 = sườn lên thứ nhất)
    realtime t_cs_fall = 0.0;
    realtime t_cs_rise = 0.0;
    int n_frames = 0;
    semaphore lock;

    function new(virtual tt_if vif);
      this.vif = vif;
      lock = new(1);
    endfunction

    local function real hp();
      return half_ns + ((jitter_ns > 0) ? real'($urandom_range(0, jitter_ns)) : 0.0);
    endfunction

    // Phát nbits bit đầu của mosi (mosi[0] là bit đầu tiên trên dây), thu miso[i] ở sườn lên thứ i + 1.
    // nbits < 56: cs_n lên sau sườn xuống thứ nbits (huỷ khung); nbits > 56: thừa sườn SCLK trong cùng lần cs_n = 0.
    task xfer_bits(input bit mosi [$], input int nbits, output bit miso [$]);
      lock.get();
      miso.delete();
      t_rise.delete();
      if (phase_ns >= 0.0) begin
        @(posedge vif.clk);
        #(phase_ns);
      end else if (rand_phase) begin
        #(real'($urandom_range(0, 39)) + 0.25);
      end
      vif.cs_n  = 1'b0;
      t_cs_fall = $realtime;
      vif.mosi  = (mosi.size() > 0) ? mosi[0] : 1'b0;
      #(lead_ns);
      for (int i = 0; i < nbits; i++) begin
        miso.push_back(vif.miso);       // giá trị MISO ngay trước sườn lên
        vif.sclk = 1'b1;
        t_rise.push_back($realtime);
        #(hp());
        vif.sclk = 1'b0;
        vif.mosi = (i + 1 < mosi.size()) ? mosi[i + 1] : 1'b0;
        if (i + 1 < nbits) #(hp());
        else #(lag_ns);
      end
      vif.cs_n  = 1'b1;
      t_cs_rise = $realtime;
      vif.mosi  = 1'b0;
      #(gap_ns);
      n_frames++;
      lock.put();
    endtask

    // Khung 56 bit {cmd, 0x00, data[31:0], 0x00}; trả về 56 bit MISO (bit 55 = bit đầu tiên trên dây, như MOSI).
    // nbits < 56: các bit MISO chưa thu được bằng 0.
    task frame(input logic [7:0] cmd, input logic [31:0] data, input int nbits, output logic [55:0] miso_w);
      logic [55:0] w = {cmd, 8'h00, data, 8'h00};
      bit q [$];
      bit r [$];
      for (int i = SPI_BITS - 1; i >= 0; i--) q.push_back(w[i]);
      xfer_bits(q, nbits, r);
      miso_w = '0;
      foreach (r[i]) if (i < SPI_BITS) miso_w[SPI_BITS - 1 - i] = r[i];
    endtask
  endclass

endpackage
