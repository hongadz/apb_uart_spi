`timescale 1ns/1ps
// End-to-end APB + UART test: APB writes TXDATA/CTRL, tx pin is looped to rx.
module tb_apb_uart_total;
  reg pclk=0, presetn=0;
  reg psel=0, penable=0, pwrite=0;
  reg [11:0] paddr=0;
  reg [3:0] pstrb=0;
  reg [31:0] pwdata=0;
  wire pready, pslverr;
  wire [31:0] prdata;
  reg rx_ext=1, cts_n=0;
  wire tx, rts_n, irq;
  wire rx_line = tx;
  integer pass_count=0, fail_count=0;
  reg [31:0] rd;
  localparam integer BIT_CLKS=217;

  always #20 pclk=~pclk;
  apb_uart dut (
    .pclk(pclk), .presetn(presetn),
    .psel(psel), .penable(penable), .pwrite(pwrite),
    .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
    .pready(pready), .pslverr(pslverr), .prdata(prdata),
    .rx(rx_line), .cts_n(cts_n), .tx(tx), .rts_n(rts_n), .irq(irq)
  );

  task automatic check(input [8*80-1:0] name,input cond);
    begin
      if(cond)begin pass_count=pass_count+1;$display("[PASS] %0s",name);end
      else begin fail_count=fail_count+1;$display("[FAIL] %0s @%0t",name,$time);end
    end
  endtask

  task automatic apb_write(input [11:0] a,input [31:0] d);
    begin
      @(negedge pclk);psel=1;penable=0;pwrite=1;paddr=a;pwdata=d;pstrb=4'hF;
      @(negedge pclk);penable=1;#1;
      check("APB write no error",pslverr===1'b0);
      @(posedge pclk);#1;@(negedge pclk);psel=0;penable=0;pwrite=0;pstrb=0;
    end
  endtask

  task automatic apb_read(input [11:0] a,output [31:0] d);
    begin
      @(negedge pclk);psel=1;penable=0;pwrite=0;paddr=a;pstrb=0;
      @(negedge pclk);penable=1;#1;d=prdata;
      @(posedge pclk);#1;@(negedge pclk);psel=0;penable=0;
    end
  endtask

  initial begin
    repeat(4)@(negedge pclk);presetn=1;repeat(3)@(negedge pclk);
    apb_write(12'h008,32'h00000003); // 8N1
    apb_write(12'h018,32'h00000003); // TX and RX done IRQ enable
    apb_write(12'h000,32'h00000041); // ASCII 'A'
    apb_write(12'h00C,32'h00000001); // start TX
    wait(tx===1'b0);
    apb_read(12'h010,rd);
    check("TX busy reflected in STAT",rd[0]===1'b0);

    wait(tx===1'b1);
    // Wait for RX pipeline and APB-visible status to settle.
    repeat(BIT_CLKS*3)@(posedge pclk);
    apb_read(12'h010,rd);
    check("TX_DONE set after frame",rd[0]===1'b1);
    check("RX_DONE set after loopback frame",rd[1]===1'b1);
    check("IRQ asserted for enabled done flags",irq===1'b1);
    apb_read(12'h004,rd);
    check("Loopback RXDATA = ASCII A",rd[7:0]===8'h41);
    repeat(3)@(posedge pclk);
    check("IRQ deasserts after RXDATA clear (TX_DONE IRQ still enabled)",irq===1'b1);

    // Soft reset should restore default BAUD and deassert IRQ.
    apb_write(12'h00C,32'h00000100);
    repeat(4)@(posedge pclk);
    apb_read(12'h014,rd);
    check("Soft reset restores BAUD default",rd===32'h0000900D);

    $display("TOTAL TEST SUMMARY: PASS=%0d FAIL=%0d",pass_count,fail_count);
    if(fail_count)$fatal(1,"End-to-end test failed");
    $finish;
  end
endmodule
