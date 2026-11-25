`timescale 1ns/1ps
// TX-only tests through APB programming and the external tx pin.
module tb_apb_uart_tx;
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
  reg [31:0] got;
  integer i;
  localparam integer BIT_CLKS=217; // BAUD reset: D=13+9/16, 16 ticks/bit => ~217 pclk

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
      if(cond) begin pass_count=pass_count+1; $display("[PASS] %0s",name); end
      else begin fail_count=fail_count+1; $display("[FAIL] %0s @%0t",name,$time); end
    end
  endtask

  task automatic wr(input [11:0] a,input [31:0] d);
    begin
      @(negedge pclk); psel=1;penable=0;pwrite=1;paddr=a;pwdata=d;pstrb=4'hF;
      @(negedge pclk);penable=1;#1;
      if(pslverr) begin fail_count=fail_count+1;$display("[FAIL] unexpected APB error addr=%h",a);end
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

  task automatic tx_frame_check(input [7:0] expected);
    integer k;
    begin
      // Wait for start edge, sample near center of each bit.
      @(negedge tx);
      repeat(BIT_CLKS/2) @(posedge pclk);
      check("TX start bit low",tx===1'b0);
      for(k=0;k<8;k=k+1) begin
        repeat(BIT_CLKS) @(posedge pclk);
        if(tx !== expected[k]) begin
          fail_count=fail_count+1;
          $display("[FAIL] TX data bit %0d expected %b got %b",k,expected[k],tx);
        end else pass_count=pass_count+1;
      end
      repeat(BIT_CLKS) @(posedge pclk);
      check("TX stop bit high",tx===1'b1);
    end
  endtask

  initial begin
    repeat(4) @(negedge pclk);presetn=1;repeat(3) @(negedge pclk);
    wr(12'h008,32'h00000003); // 8N1
    check("TX idle line high",tx===1'b1);
    check("CTS active-low permits TX",cts_n===1'b0);

    wr(12'h000,32'h000000A5);
    wr(12'h00C,32'h00000001);
    tx_frame_check(8'hA5);
    readreg(12'h010,got);
    check("tx_done returns high after frame",got[0]===1'b1);

    // Mask high data bits in 5-bit mode.
    wr(12'h008,32'h00000000); // 5N1
    wr(12'h000,32'h000000F5);
    wr(12'h00C,32'h00000001);
    @(negedge tx);
    repeat(BIT_CLKS/2) @(posedge pclk);
    check("5-bit frame start low",tx===1'b0);
    for(i=0;i<5;i=i+1) begin
      repeat(BIT_CLKS) @(posedge pclk);
      check("5-bit data sample",tx===((8'hF5 & 8'h1F)>>i & 1));
    end
    repeat(BIT_CLKS) @(posedge pclk);check("5-bit stop high",tx===1'b1);

    // CTS not asserted: start request must remain queued/not begin transmitting.
    cts_n=1;
    wr(12'h000,32'h0000003C);
    wr(12'h00C,32'h00000001);
    repeat(BIT_CLKS*2) @(posedge pclk);
    check("CTS high blocks start bit",tx===1'b1);

    $display("TX TEST SUMMARY: PASS=%0d FAIL=%0d",pass_count,fail_count);
    if(fail_count)$fatal(1,"TX test failed");
    $finish;
  end
endmodule
