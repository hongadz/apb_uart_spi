`timescale 1ns/1ps
// RX-only tests. External UART stimulus is applied to rx; results read via APB.
module tb_apb_uart_rx;
  reg pclk=0, presetn=0;
  reg psel=0, penable=0, pwrite=0;
  reg [11:0] paddr=0;
  reg [3:0] pstrb=0;
  reg [31:0] pwdata=0;
  wire pready, pslverr;
  wire [31:0] prdata;
  reg rx=1, cts_n=0;
  wire tx, rts_n, irq;
  integer pass_count=0, fail_count=0;
  reg [31:0] rd;
  localparam integer BIT_CLKS=217;

  always #20 pclk=~pclk;
  apb_uart dut (
    .pclk(pclk), .presetn(presetn),
    .psel(psel), .penable(penable), .pwrite(pwrite),
    .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
    .pready(pready), .pslverr(pslverr), .prdata(prdata),
    .rx(rx), .cts_n(cts_n), .tx(tx), .rts_n(rts_n), .irq(irq)
  );

  task automatic check(input [8*80-1:0] name,input cond);
    begin
      if(cond) begin pass_count=pass_count+1;$display("[PASS] %0s",name);end
      else begin fail_count=fail_count+1;$display("[FAIL] %0s @%0t",name,$time);end
    end
  endtask

  task automatic wr(input [11:0] a,input [31:0] d);
    begin
      @(negedge pclk);psel=1;penable=0;pwrite=1;paddr=a;pwdata=d;pstrb=4'hF;
      @(negedge pclk);penable=1;#1;
      if(pslverr)begin fail_count=fail_count+1;$display("[FAIL] APB write error %h",a);end
      @(posedge pclk);#1;@(negedge pclk);psel=0;penable=0;pwrite=0;pstrb=0;
    end
  endtask

  task automatic readreg(input [11:0] a,output [31:0] d);
    begin
      @(negedge pclk);psel=1;penable=0;pwrite=0;paddr=a;pstrb=0;
      @(negedge pclk);penable=1;#1;d=prdata;
      @(posedge pclk);#1;@(negedge pclk);psel=0;penable=0;
    end
  endtask

  task automatic uart_send_8n1(input [7:0] data,input stop_level);
    integer k;
    begin
      @(negedge pclk);rx=0; // start
      repeat(BIT_CLKS) @(negedge pclk);
      for(k=0;k<8;k=k+1) begin rx=data[k];repeat(BIT_CLKS) @(negedge pclk);end
      rx=stop_level;repeat(BIT_CLKS) @(negedge pclk);
      rx=1;repeat(BIT_CLKS*2) @(negedge pclk);
    end
  endtask

  initial begin
    repeat(4) @(negedge pclk);presetn=1;repeat(3) @(negedge pclk);
    wr(12'h008,32'h00000003); // 8N1, RX enabled
    check("RTS asserted low when RX buffer empty",rts_n===1'b0);

    fork
      uart_send_8n1(8'h5A,1'b1);
    join
    readreg(12'h010,rd);
    check("RX_DONE set after valid frame",rd[1]===1'b1);
    readreg(12'h004,rd);
    check("RXDATA equals 0x5A",rd[7:0]===8'h5A);
    readreg(12'h010,rd);
    check("RX_DONE cleared by RXDATA read",rd[1]===1'b0);
    check("RTS low again after RXDATA read",rts_n===1'b0);

    // Bad stop bit must set frame_err.
    uart_send_8n1(8'hC3,1'b0);
    readreg(12'h010,rd);
    check("Frame error set for low stop bit",rd[6]===1'b1);
    readreg(12'h004,rd); // clear sticky status flags

    // RX disabled: RTS must be high and input frame ignored.
    wr(12'h008,32'h00000043); // 8N1 + rx_dis bit 6
    check("RTS high when RX disabled",rts_n===1'b1);
    uart_send_8n1(8'h96,1'b1);
    readreg(12'h010,rd);
    check("RX_DONE remains clear when RX disabled",rd[1]===1'b0);

    $display("RX TEST SUMMARY: PASS=%0d FAIL=%0d",pass_count,fail_count);
    if(fail_count)$fatal(1,"RX test failed");
    $finish;
  end
endmodule
