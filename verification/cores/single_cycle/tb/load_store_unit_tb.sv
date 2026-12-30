`timescale 1ns/1ps

module load_store_unit_tb;
    import decode_ctrl_pkg::*;
    import alu_op_pkg::*;
    import imm_sel_pkg::*;

    logic [31:0] alu_result, rs2_data, dmem_rdata;
    logic [2:0] funct3;
    logic mem_read, mem_write;
    wire [31:0] dmem_addr, dmem_wdata, load_result;
    wire [3:0] dmem_wstrb;
    wire misalign;
    integer checks = 0;

    load_store_unit dut (.*);

    // Actual decoded memory datapath, with an external guard representative
    // of v0.1. The harness controls permission to execute independently.
    localparam logic [31:0] BASE_ADDR = 32'h0000_1000;
    localparam integer DEPTH_WORDS = 3;
    logic clk = 0, request_allowed;
    logic [31:0] instr, int_rs1_data, int_rs2_data;
    wire [31:0] int_imm, int_alu_result, int_addr, int_wdata, int_rdata, int_load_result;
    wire [31:0] alu_a, alu_b;
    wire [3:0] int_wstrb, alu_op;
    wire [2:0] int_funct3, imm_sel;
    wire [1:0] alu_src_a, wb_sel;
    wire alu_src_b, int_mem_read, int_mem_write, illegal_instr, reg_write;
    wire int_misalign, access_fault, fault_now, execute_en, dmem_ren, dmem_wen;

    logic [7:0] expected_bytes [0:4*DEPTH_WORDS-1];

    instruction_decoder decoder (
        .instr(instr), .opcode(), .funct3(int_funct3), .funct7(), .rs1(), .rs2(), .rd(),
        .alu_op(alu_op), .imm_sel(imm_sel), .alu_src_a(alu_src_a), .alu_src_b(alu_src_b),
        .exec_sel(), .wb_sel(wb_sel), .next_pc_sel(), .branch_en(), .reg_write(reg_write),
        .mem_read(int_mem_read), .mem_write(int_mem_write), .illegal_instr(illegal_instr),
        .ecall_req(), .ebreak_req()
    );
    immediate_generator immgen (.instr(instr), .imm_sel(imm_sel), .imm(int_imm));
    assign alu_a = (alu_src_a == ALU_SRC_A_PC) ? 32'b0 :
                   (alu_src_a == ALU_SRC_A_ZERO) ? 32'b0 : int_rs1_data;
    assign alu_b = alu_src_b ? int_imm : int_rs2_data;
    alu alu_dut (.a(alu_a), .b(alu_b), .alu_op(alu_op), .alu_result(int_alu_result));

    load_store_unit integrated (
        .alu_result(int_alu_result), .rs2_data(int_rs2_data), .funct3(int_funct3),
        .mem_read(int_mem_read), .mem_write(int_mem_write), .dmem_rdata(int_rdata),
        .dmem_addr(int_addr), .dmem_wdata(int_wdata), .dmem_wstrb(int_wstrb),
        .load_result(int_load_result), .misalign(int_misalign)
    );
    data_memory #(.DEPTH_WORDS(DEPTH_WORDS), .BASE_ADDR(BASE_ADDR)) dmem (
        .clk(clk), .dmem_addr(int_addr), .dmem_ren(dmem_ren), .dmem_wen(dmem_wen),
        .dmem_wdata(int_wdata), .dmem_wstrb(int_wstrb),
        .dmem_rdata(int_rdata), .dmem_access_fault(access_fault)
    );
    assign fault_now = illegal_instr || ((int_mem_read || int_mem_write) &&
                                         (int_misalign || access_fault));
    assign execute_en = request_allowed && !fault_now;
    assign dmem_ren = execute_en && int_mem_read;
    assign dmem_wen = execute_en && int_mem_write;

    typedef struct packed {
        logic [31:0] wdata;
        logic [3:0]  wstrb;
        logic [31:0] loaded;
        logic        misaligned;
    } expected_t;

    // Independent byte-oriented reference: select the access size, check
    // address modulo size, then assemble bytes and extend as an integer.
    function automatic expected_t reference_lsu(
        input logic [31:0] addr, source, read_word,
        input logic [2:0] op,
        input logic read_req, write_req
    );
        expected_t result;
        integer size, offset;
        logic [31:0] raw, store_word;
        logic [3:0] store_mask;
        result = '0;
        size = 0;
        if (read_req && !write_req) begin
            case (op)
                0, 4: size = 1;
                1, 5: size = 2;
                2: size = 4;
                default: ;
            endcase
        end
        if (write_req && !read_req) begin
            case (op)
                0: size = 1;
                1: size = 2;
                2: size = 4;
                default: ;
            endcase
        end
        if (size == 0)
            return result;

        result.misaligned = ((addr % size) != 0);
        if (result.misaligned)
            return result;

        offset = addr % 4;
        raw = 0;
        store_word = 0;
        store_mask = 0;
        for (integer i = 0; i < size; i = i + 1) begin
            if (write_req) begin
                store_mask[offset+i] = 1;
                store_word[8*(offset+i) +: 8] = source[8*i +: 8];
            end
            if (read_req)
                raw[8*i +: 8] = read_word[8*(offset+i) +: 8];
        end
        result.wdata = store_word;
        result.wstrb = store_mask;
        if (read_req) begin
            if (op < 2 && raw[8*size-1])
                raw = raw - (32'd1 << (8*size));
            result.loaded = raw;
        end
        return result;
    endfunction

    task automatic check_direct(
        input string label_text,
        input logic [31:0] addr, source, word_data,
        input logic [2:0] op,
        input logic read_req, write_req
    );
        expected_t expected;
        alu_result = addr;
        rs2_data = source;
        dmem_rdata = word_data;
        funct3 = op;
        mem_read = read_req;
        mem_write = write_req;
        expected = reference_lsu(addr, source, word_data, op, read_req, write_req);
        #1;
        checks = checks + 1;
        if ({dmem_addr, dmem_wdata, dmem_wstrb, load_result, misalign} !== {addr, expected})
            $fatal(1, "FAIL %0d %s: addr=%h f3=%b expected=%h actual=%h",
                   checks, label_text, addr, op, expected,
                   {dmem_wdata, dmem_wstrb, load_result, misalign});
        $display("PASS %04d: direct %s ea=%h source=%h rdata=%h f3=%b read=%b write=%b addr=%h wdata=%h strb=%b result=%h misalign=%b",
                 checks, label_text, alu_result, rs2_data, dmem_rdata, funct3, mem_read, mem_write,
                 dmem_addr, dmem_wdata, dmem_wstrb, load_result, misalign);
        #1;
    endtask

    function automatic logic [31:0] encode_load(input logic [2:0] op, input logic [11:0] offset);
        return {offset, 5'd6, op, 5'd5, 7'h03};
    endfunction

    function automatic logic [31:0] encode_store(input logic [2:0] op, input logic [11:0] offset);
        return {offset[11:5], 5'd7, 5'd6, op, offset[4:0], 7'h23};
    endfunction

    task automatic check_integrated(
        input string label_text,
        input logic [31:0] expected_addr,
        input logic [2:0] expected_f3,
        input logic expected_read, expected_write, expected_illegal,
        input logic [31:0] expected_imm
    );
        expected_t expected;
        logic expected_access, expected_fault, expected_enable, expected_ren, expected_wen;
        logic [31:0] expected_word;
        integer word_start;
        expected_access = !(expected_addr >= BASE_ADDR &&
                            {32'b0, expected_addr} < ({32'b0, BASE_ADDR} + 4*DEPTH_WORDS));
        expected = reference_lsu(expected_addr, int_rs2_data, 0,
                                 expected_f3, expected_read, expected_write);
        expected_fault = expected_illegal || ((expected_read || expected_write) &&
                                             (expected.misaligned || expected_access));
        expected_enable = request_allowed && !expected_fault;
        expected_ren = expected_enable && expected_read;
        expected_wen = expected_enable && expected_write;
        expected_word = 0;
        if (expected_ren) begin
            word_start = (expected_addr - BASE_ADDR) & 32'hffff_fffc;
            for (integer lane = 0; lane < 4; lane = lane + 1)
                expected_word[8*lane +: 8] = expected_bytes[word_start+lane];
        end
        expected = reference_lsu(expected_addr, int_rs2_data, expected_word,
                                 expected_f3, expected_read, expected_write);

        checks = checks + 1;
        if ({int_imm, int_alu_result, int_funct3, int_mem_read, int_mem_write, illegal_instr} !==
            {expected_imm, expected_addr, expected_f3, expected_read, expected_write, expected_illegal})
            $fatal(1, "FAIL %0d %s decoder/ALU: instr=%h imm=%h ea=%h", checks, label_text,
                   instr, int_imm, int_alu_result);
        if (expected_read && {reg_write, wb_sel} !== {1'b1, WB_LOAD})
            $fatal(1, "FAIL %0d %s load write-back selection", checks, label_text);
        if (expected_write && reg_write !== 1'b0)
            $fatal(1, "FAIL %0d %s store register write request", checks, label_text);
        if ({int_addr, int_wdata, int_wstrb, int_load_result, int_misalign} !== {expected_addr, expected})
            $fatal(1, "FAIL %0d %s LSU outputs: expected=%h actual=%h", checks, label_text,
                   expected, {int_wdata, int_wstrb, int_load_result, int_misalign});
        if ({access_fault, fault_now, execute_en, dmem_ren, dmem_wen, int_rdata} !==
            {expected_access, expected_fault, expected_enable, expected_ren, expected_wen, expected_word})
            $fatal(1, "FAIL %0d %s DMEM/guard: rdata=%h access_fault=%b ren=%b wen=%b",
                   checks, label_text, int_rdata, access_fault, dmem_ren, dmem_wen);

        $display("PASS %04d: integration %s clk=%b instr=%h base=%h source=%h imm=%h ea=%h f3=%b read=%b write=%b allow=%b addr=%h wdata=%h strb=%b rdata=%h result=%h misalign=%b access=%b illegal=%b fault=%b execute=%b ren=%b wen=%b",
                 checks, label_text, clk, instr, int_rs1_data, int_rs2_data, int_imm,
                 int_alu_result, int_funct3, int_mem_read, int_mem_write, request_allowed,
                 int_addr, int_wdata, int_wstrb, int_rdata, int_load_result, int_misalign,
                 access_fault, illegal_instr, fault_now, execute_en, dmem_ren, dmem_wen);
    endtask

    // Update the byte reference only on the authorized rising edge. The
    // expected write decision comes from the independent alignment/range
    // model, rather than the DUT's actual enable or strobe.
    task automatic transaction(
        input string label_text,
        input logic [31:0] word, base_data, source, expected_addr, expected_imm,
        input logic [2:0] expected_f3,
        input logic expected_read, expected_write, expected_illegal, allow_request
    );
        expected_t expected;
        integer offset;
        logic [3:0] expected_strobe;
        logic [31:0] expected_store_data;
        instr = word;
        int_rs1_data = base_data;
        int_rs2_data = source;
        request_allowed = allow_request;
        #1;
        check_integrated({label_text, " before edge"}, expected_addr, expected_f3,
                         expected_read, expected_write, expected_illegal, expected_imm);
        expected = reference_lsu(expected_addr, source, 0, expected_f3, expected_read, expected_write);
        clk = 1;
        if (allow_request && expected_write && !expected_illegal && !expected.misaligned &&
            expected_addr >= BASE_ADDR && expected_addr < BASE_ADDR + 4*DEPTH_WORDS) begin
            offset = (expected_addr - BASE_ADDR) & 32'hffff_fffc;
            expected_strobe = expected.wstrb;
            expected_store_data = expected.wdata;
            for (integer lane = 0; lane < 4; lane = lane + 1)
                if (expected_strobe[lane])
                    expected_bytes[offset+lane] = expected_store_data[8*lane +: 8];
        end
        #1;
        check_integrated({label_text, " after edge"}, expected_addr, expected_f3,
                         expected_read, expected_write, expected_illegal, expected_imm);
        clk = 0;
        #1;
    endtask

    task automatic load_access(
        input string label_text, input logic [2:0] op,
        input logic [31:0] base_data, offset, expected_addr,
        input logic allow_request
    );
        transaction(label_text, encode_load(op, offset[11:0]), base_data, 0,
                    expected_addr, offset, op, 1, 0, 0, allow_request);
    endtask

    task automatic store_access(
        input string label_text, input logic [2:0] op,
        input logic [31:0] base_data, offset, source, expected_addr,
        input logic allow_request
    );
        transaction(label_text, encode_store(op, offset[11:0]), base_data, source,
                    expected_addr, offset, op, 0, 1, 0, allow_request);
    endtask

    logic [31:0] patterns [0:5];
    logic [31:0] addresses [0:5];

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("load_store_unit_tb.vcd");
            $dumpvars(0, load_store_unit_tb);
        end
        instr = 32'h0000_0013;
        int_rs1_data = 0;
        int_rs2_data = 0;
        request_allowed = 0;

        patterns[0] = 32'h80ff_7f00;
        patterns[1] = 32'h7fff_8000;
        patterns[2] = 32'h0000_0000;
        patterns[3] = 32'hffff_ffff;
        patterns[4] = 32'h0102_0304;
        patterns[5] = 32'h8001_7ffe;
        addresses[0] = 32'h0000_0000;
        addresses[1] = 32'h0000_03fc;
        addresses[2] = 32'hffff_fffc;
        addresses[3] = 32'h8000_0000;
        addresses[4] = 32'h0000_1000;
        addresses[5] = 32'h7fff_fffc;

        for (integer p = 0; p < 6; p = p + 1)
            for (integer req = 0; req < 4; req = req + 1)
                for (integer op = 0; op < 8; op = op + 1)
                    for (integer lane = 0; lane < 4; lane = lane + 1)
                        check_direct("operand/lane/control matrix",
                                     addresses[p] + lane, patterns[(p+1)%6], patterns[p],
                                     op[2:0], req[0], req[1]);

        check_direct("misaligned LH with unknown read", 1, 0, 'x, 1, 1, 0);
        check_direct("misaligned LW with high impedance read", 2, 0, 'z, 2, 1, 0);
        check_direct("misaligned SH independent of read", 3, 'h12345678, 'x, 1, 0, 1);
        check_direct("valid SB independent of read", 3, 'h12345678, 'x, 0, 0, 1);
        check_direct("idle independent of read", 3, 0, 'x, 2, 0, 0);
        check_direct("recovery LBU", 3, 0, 'h80ff7f00, 4, 1, 0);

        store_access("initialize SW 0", 2, 'h1000, 0, 'h80ff7f00, 'h1000, 1);
        store_access("initialize SW 1", 2, 'h1000, 4, 'h7fff8000, 'h1004, 1);
        store_access("initialize SW 2", 2, 'h1000, 8, 'h01234567, 'h1008, 1);

        for (integer i = 0; i < 12; i = i + 1) begin
            load_access("LB all bytes", 0, 'h1008, i-8, 'h1000+i, 1);
            load_access("LBU all bytes", 4, 'h1008, i-8, 'h1000+i, 1);
        end
        for (integer i = 0; i < 12; i = i + 2) begin
            load_access("LH all halfwords", 1, 'h1008, i-8, 'h1000+i, 1);
            load_access("LHU all halfwords", 5, 'h1008, i-8, 'h1000+i, 1);
        end
        for (integer i = 0; i < 12; i = i + 4)
            load_access("LW all words", 2, 'h1008, i-8, 'h1000+i, 1);

        for (integer lane = 0; lane < 4; lane = lane + 1) begin
            store_access("SB each lane", 0, 'h1000, lane, 'hface00a0+lane, 'h1000+lane, 1);
            load_access("LW after SB", 2, 'h1000, 0, 'h1000, 1);
        end
        store_access("SH low lane", 1, 'h1008, -4, 'hfeefcafe, 'h1004, 1);
        load_access("LW after low SH", 2, 'h1004, 0, 'h1004, 1);
        store_access("SH high lane", 1, 'h1008, -2, 'hdeedbabe, 'h1006, 1);
        load_access("LW after high SH", 2, 'h1004, 0, 'h1004, 1);
        store_access("SW last word", 2, 'h1008, 0, 'h11223344, 'h1008, 1);
        load_access("LW after SW", 2, 'h1008, 0, 'h1008, 1);
        store_access("SB last byte", 0, 'h1008, 3, 'h123456fe, 'h100b, 1);
        load_access("LW after last SB", 2, 'h1008, 0, 'h1008, 1);
        store_access("SH last halfword", 1, 'h1008, 2, 'h1234ff00, 'h100a, 1);
        load_access("LW after last SH", 2, 'h1008, 0, 'h1008, 1);

        for (integer lane = 1; lane < 4; lane = lane + 2) begin
            load_access("misaligned LH", 1, 'h1000, lane, 'h1000+lane, 1);
            load_access("misaligned LHU", 5, 'h1000, lane, 'h1000+lane, 1);
            store_access("misaligned SH", 1, 'h1000, lane, 'hffffffff, 'h1000+lane, 1);
        end
        for (integer lane = 1; lane < 4; lane = lane + 1) begin
            load_access("misaligned LW", 2, 'h1000, lane, 'h1000+lane, 1);
            store_access("misaligned SW", 2, 'h1000, lane, 'hffffffff, 'h1000+lane, 1);
        end

        load_access("LB below base", 0, 'h1000, -1, 'h0fff, 1);
        load_access("LBU above end", 4, 'h1008, 4, 'h100c, 1);
        store_access("SW out of range alias", 2, 'h1000, 16, 'hffffffff, 'h1010, 1);
        store_access("SB below base", 0, 'h1000, -1, 'hffffffff, 'h0fff, 1);
        load_access("LH above end", 1, 'h1008, 4, 'h100c, 1);
        store_access("SH misalign and range", 1, 'h1008, 5, 'hffffffff, 'h100d, 1);
        load_access("ALU address wrap", 2, 'hffffffff, 1, 0, 1);
        load_access("highest address", 0, 0, -1, 'hffffffff, 1);

        store_access("externally disabled SW", 2, 'h1000, 0, 'hffffffff, 'h1000, 0);
        load_access("externally disabled LW", 2, 'h1000, 0, 'h1000, 0);

        transaction("illegal load", encode_load(3, 0), 'h1000, 0,
                    'h1000, 0, 3, 0, 0, 1, 1);
        transaction("illegal store", encode_store(5, 0), 'h1000, 0,
                    'h1000, 0, 5, 0, 0, 1, 1);
        transaction("non-memory ADDI", 32'h0013_0293, 'h1000, 0,
                    'h1001, 1, 0, 0, 0, 0, 1);

        for (integer i = 0; i < 12; i = i + 4)
            load_access("final memory readback", 2, 'h1000, i, 'h1000+i, 1);

        $display("PASS: all %0d load/store unit checks passed.", checks);
        $finish;
    end
endmodule
