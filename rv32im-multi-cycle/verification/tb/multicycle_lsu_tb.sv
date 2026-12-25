`timescale 1ns/1ps

module multicycle_lsu_tb;
    import control_pkg::*;

    logic [31:0] instr, alu_result, aluout, b, mdr;
    logic write_allowed;
    decoded_t decoded;
    state_t state;
    wire [31:0] dmem_addr, dmem_wdata, load_result;
    wire [3:0] dmem_wstrb, load_mask;
    wire data_misalign;
    integer checks = 0;

    multicycle_decoder decoder (.instr(instr), .decoded(decoded));
    multicycle_lsu dut (
        .decoded(decoded), .state(state), .alu_result(alu_result),
        .aluout(aluout), .b(b), .mdr(mdr), .write_allowed(write_allowed),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb),
        .load_result(load_result), .load_mask(load_mask), .data_misalign(data_misalign)
    );

    task automatic verify(input logic [31:0] addr, input logic bad,
                          input logic [3:0] rmask, wstrb,
                          input logic [31:0] rvalue, wvalue);
        begin
            #1;
            if ({dmem_addr, data_misalign, load_mask, dmem_wstrb, load_result, dmem_wdata}
                !== {addr, bad, rmask, wstrb, rvalue, wvalue})
                $fatal(1, "instr=%h state=%d addr=%h/%h misalign=%b/%b masks=%h%h/%h%h load=%h/%h store=%h/%h",
                       instr, state, dmem_addr, addr, data_misalign, bad,
                       load_mask, dmem_wstrb, rmask, wstrb, load_result, rvalue, dmem_wdata, wvalue);
            checks = checks + 1;
        end
    endtask

    // Build the reference one byte at a time, independent of the DUT shifts.
    task automatic exercise(input bit store, input logic [2:0] f,
                            input integer offset, input logic [31:0] raw);
        integer size;
        logic [31:0] addr, read_value, write_value;
        logic [3:0] mask;
        logic bad;
        begin
            instr = {17'b0, f, 5'b0, store ? 7'h23 : 7'h03};
            addr = 32'h0001_0100 + offset;
            b = 32'hfedc_80ab;
            mdr = raw;
            size = 0;
            case (f)
                0: size = 1;
                1: size = 2;
                2: size = 4;
                4: if (!store) size = 1;
                5: if (!store) size = 2;
                default: ;
            endcase
            bad = (size == 2 && offset % 2 != 0) || (size == 4 && offset != 0);
            mask = 0;
            read_value = 0;
            write_value = 0;
            if (!bad && size > 0) begin
                for (integer i = 0; i < size; i++) begin
                    mask[offset+i] = 1;
                    read_value[i*8 +: 8] = raw[(offset+i)*8 +: 8];
                    write_value[(offset+i)*8 +: 8] = b[i*8 +: 8];
                end
                if (f == 0 && read_value[7]) read_value[31:8] = '1;
                if (f == 1 && read_value[15]) read_value[31:16] = '1;
            end

            // Poison the unused address to distinguish EX from subsequent stages.
            aluout = ~addr;
            alu_result = addr;
            state = S_EX_MEM;
            write_allowed = 1;
            verify(addr, bad, 0, 0, 0, 0);
            if (decoded.legal !== (size != 0)) $fatal(1, "Bad memory decode %h", instr);
            aluout = addr;
            alu_result = ~addr;
            state = S_MEM_RD_REQ;
            verify(addr, bad, 0, 0, 0, 0);
            state = S_MEM_RD_CAPTURE;
            verify(addr, bad, 0, 0, 0, 0);
            state = S_MEM_WR;
            write_allowed = 0;
            verify(addr, bad, 0, 0, 0, 0);
            write_allowed = 1;
            if (store) verify(addr, bad, 0, mask, 0, write_value);
            else verify(addr, bad, 0, 0, 0, 0);
            state = S_WB_LOAD;
            if (store) verify(addr, bad, 0, 0, 0, 0);
            else verify(addr, bad, mask, 0, read_value, 0);
            state = S_FAULT;
            verify(addr, bad, 0, 0, 0, 0);
        end
    endtask

    initial begin
        for (integer op = 0; op < 2; op++)
            for (integer f = 0; f < 8; f++)
                for (integer lane = 0; lane < 4; lane++) begin
                    exercise(op[0], f[2:0], lane, 32'h80ff_7f00);
                    exercise(op[0], f[2:0], lane, 32'h7f00_80ff);
                end
        instr = 32'h0000_0013;
        state = S_MEM_WR;
        verify(aluout, 0, 0, 0, 0, 0);
        state = S_WB_LOAD;
        verify(aluout, 0, 0, 0, 0, 0);
        if (checks != 898) $fatal(1, "Incomplete LSU sweep");
        $display("PASS: 898 LSU checks");
        $finish;
    end
endmodule
