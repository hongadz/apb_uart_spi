// t_d0_lib — tiện ích riêng của bộ test đội (D*): chờ chu kỳ, lái rx bằng tay, phát khung có xung nhiễu giữa bit.

  task automatic wait_cyc(int n);
    repeat (n) @(vapb.cb);
    #1;
  endtask

  // Giữ rx ở mức v trong ns
  task automatic drive_rx(bit v, real ns);
    vuart.rx = v;
    #(ns);
  endtask

  // Phát khung như UartExtTx.send nhưng chèn một xung đảo mức rộng w_bits bit tại vị trí off_bits (tính từ đầu bit)
  // của bit thứ k trên đường truyền (0 = start bit). Xung đặt xa điểm giữa bit nên bộ thu lấy mẫu giữa bit vẫn đúng.
  task automatic send_spike(logic [7:0] d, frame_cfg_t c, real b, int k, real off_bits, real w_bits);
    logic [7:0] dm = data_mask(c, d);
    bit seq [$];
    seq.push_back(1'b0);
    for (int i = 0; i < cfg_nbits(c); i++) seq.push_back(dm[i]);
    if (c.parity_en) seq.push_back(parity_bit(c, dm));
    seq.push_back(1'b1);
    if (c.stop_bits) seq.push_back(1'b1);
    foreach (seq[i]) begin
      vuart.rx = seq[i];
      if (i == k) begin
        #(off_bits * b);
        vuart.rx = ~seq[i];
        #(w_bits * b);
        vuart.rx = seq[i];
        #((1.0 - off_bits - w_bits) * b);
      end else begin
        #(b);
      end
    end
    vuart.rx = 1'b1;
  endtask

  // Đếm số lần tx xuống 0 trong ns (dùng để chứng minh không có khung)
  task automatic count_tx_falls(real ns, output int n);
    real t_end = $realtime + ns;
    n = 0;
    fork
      begin : cnt
        forever begin
          @(negedge vuart.tx);
          n++;
        end
      end
      #(ns);
    join_any
    disable fork;
  endtask
