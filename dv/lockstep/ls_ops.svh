// Bộ sinh lệnh thanh ghi ngẫu nhiên dùng chung cho hai testbench lockstep.
// Trả về một lệnh APB: wr, addr (12 bit), strb, data.
// Phân bố: BAUD 6 %, CFG 8 %, IER 5 %, TXDATA 15 %, CTRL.start 20 %, soft_rst 2 %,
// đọc địa chỉ hợp lệ 35 %, địa chỉ ngẫu nhiên (E1) 9 %.

function automatic logic [3:0] pick_strb();
    case ($urandom_range(0, 9))
        0, 1, 2: return 4'b1111;
        3, 4:    return 4'b0011;
        5, 6:    return 4'b0001;
        7:       return 4'b0010;
        8:       return 4'b0000;
        default: return 4'($urandom);
    endcase
endfunction

task automatic gen_op(output bit wr, output logic [11:0] addr, output logic [3:0] strb,
                      output logic [31:0] data);
    int r = $urandom_range(0, 99);
    logic [11:0] dint;
    data = $urandom;
    strb = pick_strb();
    wr   = 1'b1;
    if (r < 6) begin                                   // BAUD: div_int nhỏ để có nhiều tick
        addr = 12'h014;
        dint = ($urandom_range(0, 9) < 8) ? 12'($urandom_range(1, 12)) : 12'($urandom_range(0, 300));
        data = {16'($urandom), 4'($urandom), dint};
    end else if (r < 14) begin                         // CFG: rx_dis / tx_dis ít khi bật
        addr = 12'h008;
        data[5] = ($urandom_range(0, 99) < 15);
        data[6] = ($urandom_range(0, 99) < 15);
    end else if (r < 19) begin
        addr = 12'h018;                                // IER
    end else if (r < 34) begin
        addr = 12'h000;                                // TXDATA
    end else if (r < 54) begin                         // CTRL.start
        addr = 12'h00C;
        data = {23'($urandom), 1'b0, 7'($urandom), 1'b1};
        if ($urandom_range(0, 3) == 0) data[0] = $urandom;
    end else if (r < 56) begin                         // CTRL.soft_rst
        addr = 12'h00C;
        data = {23'($urandom), 1'b1, 7'($urandom), 1'($urandom)};
        strb = ($urandom_range(0, 3) == 0) ? pick_strb() : 4'b0011;
    end else if (r < 91) begin                         // đọc thanh ghi hợp lệ (gồm idx 7)
        wr   = 1'b0;
        addr = {7'd0, 3'($urandom), 2'b00};
        strb = 4'b0000;
    end else begin                                     // địa chỉ ngẫu nhiên
        wr   = $urandom;
        addr = ($urandom_range(0, 1)) ? 12'($urandom) : {6'd0, 4'($urandom), 2'($urandom)};
        if (!wr) strb = 4'b0000;
    end
endtask
