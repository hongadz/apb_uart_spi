`timescale 1ns/1ps
// APB/register-only tests. DUT interface follows HD-APB-UART spec v1.1.
module tb_apb_uart_apb;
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

  always #20 pclk = ~pclk; // 25 MHz

  apb_uart dut (
    .pclk(pclk), .presetn(presetn),
    .psel(psel), .penable(penable), .pwrite(pwrite),
    .paddr(paddr), .pstrb(pstrb), .pwdata(pwdata),
    .pready(pready), .pslverr(pslverr), .prdata(prdata),
    .rx(rx), .cts_n(cts_n), .tx(tx), .rts_n(rts_n), .irq(irq)
  );

  task automatic check(input [8*80-1:0] name, input cond);
    begin
      if (cond) begin pass_count=pass_count+1; $display("[PASS] %0s",name); end
      else begin fail_count=fail_count+1; $display("[FAIL] %0s @%0t",name,$time); end
    end
  endtask

  task automatic apb_write(input [11:0] addr, input [31:0] data, input [3:0] strb,
                           input expected_err);
    begin
      @(negedge pclk); psel=1; penable=0; pwrite=1;
      paddr=addr; pwdata=data; pstrb=strb;
      @(negedge pclk); penable=1;
      #1; check("APB write pslverr", pslverr === expected_err);
      @(posedge pclk); #1;
      @(negedge pclk); psel=0; penable=0; pwrite=0; pstrb=0;
    end
  endtask

  task automatic apb_read(input [11:0] addr, output [31:0] data,
                          input expected_err);
    begin
      @(negedge pclk); psel=1; penable=0; pwrite=0;
      paddr=addr; pstrb=0; pwdata=0;
      @(negedge pclk); penable=1;
      #1; check("APB read pslverr", pslverr === expected_err);
      data=prdata;
      @(posedge pclk); #1;
      @(negedge pclk); psel=0; penable=0;
    end
  endtask

  initial begin
    repeat(4) @(negedge pclk); presetn=1;
    repeat(2) @(negedge pclk);

    apb_read(12'h000,rd,0); check("TXDATA reset = 0",rd==0);
    apb_read(12'h004,rd,0); check("RXDATA reset = 0",rd==0);
    apb_read(12'h010,rd,0); check("STAT reset tx_done = 1",rd[0]===1'b1);
    apb_read(12'h014,rd,0); check("BAUD reset = 0x900D",rd==32'h0000900D);
    apb_read(12'h018,rd,0); check("IER reset = 0",rd==0);

    apb_write(12'h008,32'h00000003,4'hF,0);
    apb_read(12'h008,rd,0); check("CFG write/read",rd[6:0]==7'h03);

    // Byte strobe: update low byte only, then upper byte lane.
    apb_write(12'h018,32'hA5A50005,4'b0001,0);
    apb_read(12'h018,rd,0); check("PSTRB lane 0 only",rd==32'h00000005);
    apb_write(12'h018,32'h00001200,4'b0010,0);
    apb_read(12'h018,rd,0); check("PSTRB lane 1 only",rd==32'h00001205);
    apb_write(12'h018,32'hFFFFFFFF,4'b0000,0);
    apb_read(12'h018,rd,0); check("PSTRB 0000 has no effect",rd==32'h00001205);

    // E1 invalid address, including unaligned address.
    apb_read(12'h020,rd,1); check("E1 invalid read returns zero",rd==0);
    apb_read(12'h001,rd,1);
    // E2 write to read-only registers.
    apb_write(12'h004,32'h55,4'hF,1);
    apb_write(12'h010,32'h0,4'hF,1);
    // E5 div_int = 0.
    apb_write(12'h014,32'h00009000,4'hF,1);
    apb_read(12'h014,rd,0); check("E5 rejected BAUD write leaves old value",rd==32'h900D);

    // CTRL pulse bits read back as zero.
    apb_write(12'h00C,32'h00000100,4'hF,0);
    apb_read(12'h00C,rd,0); check("CTRL soft_rst is write-one pulse/read-zero",rd[8]==0);

    $display("APB TEST SUMMARY: PASS=%0d FAIL=%0d",pass_count,fail_count);
    if (fail_count) $fatal(1,"APB test failed");
    $finish;
  end
endmodule
