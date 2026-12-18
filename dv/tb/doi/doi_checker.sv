// doi_checker — assertion cấp cổng của đội cho apb_uart (bước 5 của HD-testplan-testbench).
// Gắn vào tb_top bằng bind ở cuối file, nên không sửa file nào của khung public-tests/.
// Chỉ dùng 16 cổng của bảng spec mục 2 (bus APB và chân tx, rts_n, irq), không dùng tên phân cấp bên trong DUT.
// Vi phạm được đếm vào tb_pkg::n_errors qua sva_fail(), như tb_checker của khung, nên test chứa vi phạm sẽ FAIL.
`timescale 1ns/1ps
`default_nettype none
module doi_checker (
  input wire logic        pclk,
  input wire logic        presetn,
  input wire logic        psel,
  input wire logic        penable,
  input wire logic        pwrite,
  input wire logic [11:0] paddr,
  input wire logic [3:0]  pstrb,
  input wire logic [31:0] pwdata,
  input wire logic        pslverr,
  input wire logic [31:0] prdata,
  input wire logic        tx,
  input wire logic        rts_n,
  input wire logic        irq
);
  import tb_pkg::*;

  wire acc     = psel && penable;                          // chu kỳ truy cập APB
  wire rd      = acc && !pwrite;
  wire wr      = acc &&  pwrite;
  wire addr_ok = (paddr[1:0] == 2'b00) && (paddr <= ADDR_IER);

  // Bản sao IER và cờ "đã có start_tx" do testbench tự theo dõi từ bus (không đọc trạng thái trong DUT).
  wire wr_soft = wr && !pslverr && (paddr == ADDR_CTRL) && pstrb[1] && pwdata[8];
  logic [2:0] ier_q;
  logic       started;
  always @(posedge pclk or negedge presetn) begin
    if (!presetn) begin
      ier_q   <= 3'b000;
      started <= 1'b0;
    end else begin
      if (wr_soft)                                                   ier_q <= 3'b000;
      else if (wr && !pslverr && paddr == ADDR_IER && pstrb[0])      ier_q <= pwdata[2:0];
      if (wr && !pslverr && paddr == ADDR_CTRL && pstrb[0] && pwdata[0]) started <= 1'b1;
    end
  end

  // spec 2: trong reset tx = 1, rts_n = 1, irq = 0 (tb_checker chỉ kiểm tại sườn lên của presetn)
  ap_outputs_in_reset: assert property (@(posedge pclk) !presetn |-> (tx && rts_n && !irq))
    else sva_fail("ap_outputs_in_reset");

  // spec 2, 6.1: từ reset tới lệnh start_tx đầu tiên, đường tx nghỉ ở 1
  ap_tx_idle_until_start: assert property (@(posedge pclk) disable iff (!presetn) !started |-> tx)
    else sva_fail("ap_tx_idle_until_start");

  // spec 4, 4.4: bit rfu đọc bằng 0; CTRL đọc luôn bằng 0
  ap_rfu_read_zero: assert property (@(posedge pclk) disable iff (!presetn) (rd && addr_ok) |->
      ((paddr == ADDR_TXDATA || paddr == ADDR_RXDATA || paddr == ADDR_STAT) ? (prdata[31:8]  == '0) :
       (paddr == ADDR_CFG)                                                 ? (prdata[31:7]  == '0) :
       (paddr == ADDR_CTRL)                                                ? (prdata        == '0) :
       (paddr == ADDR_BAUD)                                                ? (prdata[31:16] == '0) :
                                                                             (prdata[31:3]  == '0)))
    else sva_fail("ap_rfu_read_zero");

  // spec 5.2: lệnh đọc ở địa chỉ hợp lệ không bao giờ lỗi
  ap_read_ok_no_err: assert property (@(posedge pclk) disable iff (!presetn) (rd && addr_ok) |-> !pslverr)
    else sva_fail("ap_read_ok_no_err");

  // spec 5.2 E1: địa chỉ ngoài bảng hoặc không căn word thì lỗi, cả đọc lẫn ghi
  ap_e1_bad_addr: assert property (@(posedge pclk) disable iff (!presetn) (acc && !addr_ok) |-> pslverr)
    else sva_fail("ap_e1_bad_addr");

  // spec 5.2 E2: ghi RXDATA hoặc STAT thì lỗi, với mọi pstrb
  ap_e2_write_ro: assert property (@(posedge pclk) disable iff (!presetn)
      (wr && (paddr == ADDR_RXDATA || paddr == ADDR_STAT)) |-> pslverr)
    else sva_fail("ap_e2_write_ro");

  // spec 5.2 E5: ghi BAUD cả hai lane 0, 1 với div_int = 0 thì lỗi
  ap_e5_div_zero: assert property (@(posedge pclk) disable iff (!presetn)
      (wr && paddr == ADDR_BAUD && pstrb[1:0] == 2'b11 && pwdata[11:0] == 12'd0) |-> pslverr)
    else sva_fail("ap_e5_div_zero");

  // spec 5.2, 6.5: lệnh ghi soft_rst (CTRL, pstrb[1] = 1, bit 8 = 1) không bao giờ lỗi
  ap_soft_rst_no_err: assert property (@(posedge pclk) disable iff (!presetn)
      (wr && paddr == ADDR_CTRL && pstrb[1] && pwdata[8]) |-> !pslverr)
    else sva_fail("ap_soft_rst_no_err");

  // spec 7: IER = 0 thì irq = 0, cho phép trễ tối đa 2 chu kỳ pclk
  ap_irq_off: assert property (@(posedge pclk) disable iff (!presetn) (ier_q == 3'b000) |-> ##[0:2] !irq)
    else sva_fail("ap_irq_off");

endmodule

// doi_top: top thứ hai, chỉ để chứa lệnh bind. Chạy với TOP="tb_top doi_top", ví dụ
//   make regress SUITE=doi FILES_F=files_doi.f TOP="tb_top doi_top"
// Thiếu doi_top thì các assertion trên không được gắn; dòng "doi_checker: đã gắn" trong sim.log cho biết đã gắn.
module doi_top;
  initial $display("doi_checker: đã gắn vào tb_top");

  bind tb_top doi_checker u_doi_chk (
  .pclk    (pclk),
  .presetn (apb.presetn),
  .psel    (apb.psel),
  .penable (apb.penable),
  .pwrite  (apb.pwrite),
  .paddr   (apb.paddr),
  .pstrb   (apb.pstrb),
  .pwdata  (apb.pwdata),
  .pslverr (apb.pslverr),
  .prdata  (apb.prdata),
  .tx      (uart.tx),
  .rts_n   (uart.rts_n),
  .irq     (uart.irq)
  );
endmodule
`default_nettype wire
