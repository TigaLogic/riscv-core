`timescale 1ns/1ps

// Cycle-level control checks. Stimulate the flags directly; no Core or memory.
module control_unit_tb;
    import control_pkg::*;
    import alu_op_pkg::*;

    logic clk = 0, rst_n = 0;
    logic [31:0] instr = 0;
    logic fetch_valid = 1, data_valid = 1, data_misalign = 0, target_misalign = 0;
    logic branch_taken = 0, mdu_busy = 0, mdu_done = 0;
    decoded_t decoded, base, extended;
    logic handshake_probe = 0;
    state_t state, next_state;
    ctrl_t ctrl;
    logic retire_valid;
    fault_cause_t fault_event;

    multicycle_decoder #(.ENABLE_M(0)) decoder (.instr(instr), .decoded(base));
    multicycle_decoder #(.ENABLE_M(1)) probe_decoder (.instr(instr), .decoded(extended));
    assign decoded = handshake_probe ? extended : base;
    control_unit dut (.*);

    // Check the complete side-effect vector, including all inactive enables.
    wire [11:0] effects = {ctrl.pc_write, ctrl.instr_pc_write, ctrl.ir_write,
        ctrl.ab_write, ctrl.aluout_write, ctrl.mdr_write, ctrl.mdu_result_write,
        ctrl.reg_write, ctrl.imem_en, ctrl.dmem_en, ctrl.dmem_we, ctrl.mdu_start};
    localparam logic [11:0] FETCH = 12'hc08, CAPTURE = 12'h200, OPERANDS = 12'h100,
        EXECUTE = 12'h080, CHANGE_PC = 12'h800, READ = 12'h004, SAVE_WORD = 12'h040,
        STORE = 12'h006, WRITE_RD = 12'h010, START = 12'h001, SAVE_M = 12'h020;
    logic [19:0] visited = 0, reset_seen = 0;
    logic [10:0] causes = 0;
    integer edges = 0, commits = 0, stops = 0;
    integer first_edge, first_commit;

    task automatic rising_edge;
        begin
            #2 clk = 1;
            #1;
            edges++;
            #2 clk = 0;
        end
    endtask

    task automatic reset_cpu;
        begin
            rst_n = 0;
            #1;
            if ({effects,retire_valid,fault_event,next_state} !== {12'b0,1'b0,NONE,S_IF_REQ})
                $fatal(1, "Reset failed to suppress effects in state %d",state);
            rising_edge();
            if (state !== S_IF_REQ) $fatal(1, "Reset destination");
            rst_n = 1;
            fetch_valid = 1;
            data_valid = 1;
            data_misalign = 0;
            target_misalign = 0;
            branch_taken = 0;
            mdu_busy = 0;
            mdu_done = 0;
            handshake_probe = 0;
        end
    endtask

    task automatic step(input state_t here, dest, input logic [11:0] enables,
                        input bit commit, input fault_cause_t cause);
        begin
            #1;
            if (state !== here || next_state !== dest || effects !== enables ||
                retire_valid !== commit || fault_event !== cause || ^ctrl === 1'bx)
                $fatal(1, "IR=%h state=%d/%d next=%d/%d grants=%h/%h retire=%b/%b cause=%d/%d",
                       instr,state,here,next_state,dest,effects,enables,retire_valid,commit,fault_event,cause);
            visited[here] = 1;
            causes[cause] = 1;
            if (!handshake_probe && (ctrl.mdu_start || ctrl.mdu_result_write || state == S_WB_MDU))
                $fatal(1, "M path reached with M disabled");
            // Assert reset away from an edge in every phase, then withdraw it.
            // This probes the immediate guard without resetting the state flop.
            rst_n = 0;
            #1;
            if (state !== here || {effects,retire_valid,fault_event,next_state} !==
                                   {12'b0,1'b0,NONE,S_IF_REQ})
                $fatal(1, "Unsafe reset before edge in %d", here);
            reset_seen[here] = 1;
            rst_n = 1;
            #1;
            if ({state,next_state,effects,retire_valid,fault_event} !== {here,dest,enables,commit,cause})
                $fatal(1, "Control failed to recover before edge in %d",here);
            if (retire_valid) commits++;
            rising_edge();
            if (state !== dest) $fatal(1, "Registered state %d expected %d",state,dest);
        end
    endtask

    task automatic alu_select(input alu_src_a_t lhs, input alu_src_b_t rhs,
                              input logic [3:0] op, input pc_src_t pc_mux);
        begin
            #1;
            if ({ctrl.alu_src_a,ctrl.alu_src_b,ctrl.alu_op,ctrl.pc_src} !== {lhs,rhs,op,pc_mux})
                $fatal(1, "ALU/PC selection state=%d instr=%h ctrl=%h",state,instr,ctrl);
        end
    endtask

    task automatic fetch(input logic [31:0] word);
        begin
            first_edge = edges;
            branch_taken = 0;
            target_misalign = 0;
            first_commit = commits;
            alu_select(A_PC,B_FOUR,ALU_ADD,PC_ALU);
            step(S_IF_REQ,S_IF_CAPTURE,FETCH,0,NONE);
            // IR is not valid during the request; use the new word only after capture.
            step(S_IF_CAPTURE,S_ID,CAPTURE,0,NONE);
            instr = word;
            #1;
        end
    endtask

    task automatic finish_instruction(input integer cycles);
        if (edges-first_edge != cycles || commits-first_commit != 1 || state !== S_IF_REQ)
            $fatal(1, "instr=%h cycles=%d expected=%d commits=%d",
                   instr,edges-first_edge,cycles,commits-first_commit);
    endtask

    task automatic wb(input state_t here, input wb_src_t source);
        begin
            #1;
            if (ctrl.wb_src !== source) $fatal(1, "Wrong WB source in %d",here);
            step(here,S_IF_REQ,instr[11:7] == 0 ? 12'b0 : WRITE_RD,1,NONE);
        end
    endtask

    task automatic stop_at(input state_t here, input fault_cause_t cause);
        begin
            step(here,S_FAULT,0,0,cause);
            // A different instruction and hostile flags cannot release FAULT.
            instr = 32'h0000000f;
            fetch_valid = 0;
            data_valid = 0;
            data_misalign = 1;
            target_misalign = 1;
            branch_taken = 1;
            mdu_done = 1;
            repeat (2) step(S_FAULT,S_FAULT,0,0,NONE);
            if (commits != first_commit) $fatal(1, "Faulting instruction retired");
            stops++;
            reset_cpu();
        end
    endtask

    task automatic alu_path(input logic [31:0] word, input alu_src_b_t rhs,
                            input logic [3:0] op);
        begin
            fetch(word);
            step(S_ID,S_EX_ALU,OPERANDS,0,NONE);
            alu_select(A_REG,rhs,op,PC_ALU);
            step(S_EX_ALU,S_WB_ALU,EXECUTE,0,NONE);
            wb(S_WB_ALU,WB_ALUOUT);
            finish_instruction(5);
        end
    endtask

    // The eight funct3 operations with funct7=0 have both R and I forms.
    task automatic alu_pair(input logic [2:0] f, input logic [3:0] expected);
        begin
            alu_path({7'd0,5'd2,5'd1,f,5'd3,7'h33},B_REG,expected);
            alu_path({7'd0,5'd2,5'd1,f,5'd3,7'h13},B_IMM,expected);
        end
    endtask

    task automatic upper(input logic [31:0] word, input alu_src_a_t lhs);
        begin
            fetch(word);
            step(S_ID,S_EX_UPPER,OPERANDS,0,NONE);
            alu_select(lhs,B_IMM,ALU_ADD,PC_ALU);
            step(S_EX_UPPER,S_WB_ALU,EXECUTE,0,NONE);
            wb(S_WB_ALU,WB_ALUOUT);
            finish_instruction(5);
        end
    endtask

    task automatic memory_path(input bit store_op, input logic [2:0] f, input integer failure);
        begin
            if (store_op) fetch({17'b0, f, 5'd1, 7'h23});
            else fetch({17'b0, f, 5'd1, 7'h03});
            step(S_ID,S_EX_MEM,OPERANDS,0,NONE);
            data_misalign = failure == 1 || failure == 3;
            data_valid = failure == 0 || failure == 1 || failure == 4;
            alu_select(A_REG,B_IMM,ALU_ADD,PC_ALU);
            if (ctrl.wb_src !== WB_ALUOUT) $fatal(1, "EX_MEM must inspect live ALU");
            if (data_misalign) begin
                if (store_op) stop_at(S_EX_MEM,STORE_MISALIGNED);
                else stop_at(S_EX_MEM,LOAD_MISALIGNED);
            end else if (!data_valid) begin
                if (store_op) stop_at(S_EX_MEM,STORE_ACCESS);
                else stop_at(S_EX_MEM,LOAD_ACCESS);
            end else begin
                if (store_op) step(S_EX_MEM,S_MEM_WR,EXECUTE,0,NONE);
                else step(S_EX_MEM,S_MEM_RD_REQ,EXECUTE,0,NONE);
                data_valid = failure != 4;
                if (!data_valid) begin
                    if (store_op) stop_at(S_MEM_WR,STORE_ACCESS);
                    else stop_at(S_MEM_RD_REQ,LOAD_ACCESS);
                end else if (store_op) begin
                    step(S_MEM_WR,S_IF_REQ,STORE,1,NONE);
                    finish_instruction(5);
                end else begin
                    step(S_MEM_RD_REQ,S_MEM_RD_CAPTURE,READ,0,NONE);
                    step(S_MEM_RD_CAPTURE,S_WB_LOAD,SAVE_WORD,0,NONE);
                    wb(S_WB_LOAD,WB_LOAD_EXTRACT);
                    finish_instruction(7);
                end
            end
        end
    endtask

    task automatic branch(input logic [2:0] f, input bit take, bad);
        begin
            fetch({17'b0,f,5'd2,7'h63});
            step(S_ID,S_EX_BRANCH_TARGET,OPERANDS,0,NONE);
            alu_select(A_INSTR_PC,B_IMM,ALU_ADD,PC_ALU);
            step(S_EX_BRANCH_TARGET,S_EX_BRANCH,EXECUTE,0,NONE);
            target_misalign = bad;
            branch_taken = take;
            case (f)
                0,1: alu_select(A_REG,B_REG,ALU_SUB,PC_ALUOUT);
                4,5: alu_select(A_REG,B_REG,ALU_SLT,PC_ALUOUT);
                6,7: alu_select(A_REG,B_REG,ALU_SLTU,PC_ALUOUT);
                default: $fatal(1, "Bad test branch");
            endcase
            if (take && bad) stop_at(S_EX_BRANCH,INSTR_MISALIGNED);
            else begin
                step(S_EX_BRANCH,S_IF_REQ,take ? CHANGE_PC : 0,1,NONE);
                finish_instruction(5);
            end
        end
    endtask

    task automatic jump(input bit indirect, bad, discard);
        begin
            if (indirect) fetch(discard ? 32'h00008067 : 32'h000080e7);
            else fetch(discard ? 32'h0080006f : 32'h008000ef);
            target_misalign = bad;
            // Fetch permission belongs to the next IF_REQ, not the jump.
            fetch_valid = 0;
            if (indirect) begin
                step(S_ID,S_EX_JALR,OPERANDS,0,NONE);
                alu_select(A_REG,B_IMM,ALU_ADD,PC_JALR_ALIGNED);
                if (bad) stop_at(S_EX_JALR,INSTR_MISALIGNED);
                else step(S_EX_JALR,S_WB_LINK,CHANGE_PC,0,NONE);
            end else begin
                step(S_ID,S_EX_JAL,OPERANDS,0,NONE);
                alu_select(A_INSTR_PC,B_IMM,ALU_ADD,PC_ALU);
                if (bad) stop_at(S_EX_JAL,INSTR_MISALIGNED);
                else step(S_EX_JAL,S_WB_LINK,CHANGE_PC,0,NONE);
            end
            if (!bad) begin
                alu_select(A_INSTR_PC,B_FOUR,ALU_ADD,PC_ALU);
                wb(S_WB_LINK,WB_ALU_LINK);
                finish_instruction(5);
                first_commit = commits;
                stop_at(S_IF_REQ,INSTR_ACCESS);
            end
        end
    endtask

    // Interface-only stimulus. No MDU implementation is part of this gate.
    task automatic handshake;
        begin
            handshake_probe = 1;
            fetch(32'h0220f1b3);
            step(S_ID,S_MDU_START,OPERANDS,0,NONE);
            mdu_busy = 1;
            repeat (2) step(S_MDU_START,S_MDU_START,0,0,NONE);
            mdu_busy = 0;
            if (ctrl.mdu_op !== 3'd7) $fatal(1, "Wrong reserved operation");
            step(S_MDU_START,S_MDU_WAIT,START,0,NONE);
            repeat (2) step(S_MDU_WAIT,S_MDU_WAIT,0,0,NONE);
            mdu_done = 1;
            step(S_MDU_WAIT,S_WB_MDU,SAVE_M,0,NONE);
            mdu_done = 0;
            wb(S_WB_MDU,WB_MDU_RESULT);
            finish_instruction(10);
            handshake_probe = 0;
        end
    endtask

    // Preserve the enum type on the forced RHS, including non-enumerated bits.
    typedef union packed {
        logic [4:0] bits;
        state_t value;
    } injected_state_t;
    injected_state_t bad_code;
    wire state_t injected_value = bad_code.value;
    initial begin
        reset_cpu();
        alu_pair(0,ALU_ADD);
        alu_pair(1,ALU_SLL);
        alu_pair(2,ALU_SLT);
        alu_pair(3,ALU_SLTU);
        alu_pair(4,ALU_XOR);
        alu_pair(5,ALU_SRL);
        alu_pair(6,ALU_OR);
        alu_pair(7,ALU_AND);
        alu_path(32'h4020d1b3,B_REG,ALU_SRA);
        alu_path(32'h402081b3,B_REG,ALU_SUB);
        alu_path(32'h41f0d193,B_IMM,ALU_SRA);
        alu_path(32'h00000013,B_IMM,ALU_ADD);
        upper(32'hfffff0b7,A_ZERO);
        upper(32'h00001097,A_INSTR_PC);
        for (integer f = 0; f < 8; f++) begin
            if (f <= 2 || f == 4 || f == 5) memory_path(0,f[2:0],0);
            if (f <= 2) memory_path(1,f[2:0],0);
            if (f <= 1 || f >= 4)
                for (integer flags = 0; flags < 4; flags++)
                    branch(f[2:0],flags[0],flags[1]);
        end
        for (integer failure = 1; failure <= 4; failure++) begin
            memory_path(0,2,failure);
            memory_path(1,1,failure);
        end
        for (integer kind = 0; kind < 2; kind++) begin
            jump(kind[0],0,0);
            jump(kind[0],0,1);
            jump(kind[0],1,0);
        end
        fetch(32'h0ff0000f);
        step(S_ID,S_IF_REQ,0,1,NONE);
        finish_instruction(3);
        fetch(32'h00000073);
        stop_at(S_ID,ECALL);
        fetch(32'h00100073);
        stop_at(S_ID,EBREAK);
        fetch(32'h0000100f);
        stop_at(S_ID,ILLEGAL_INSTR);
        fetch(32'hffffffff);
        stop_at(S_ID,ILLEGAL_INSTR);
        for (integer op = 0; op < 8; op++) begin
            fetch({7'd1,5'd2,5'd1,op[2:0],5'd3,7'h33});
            stop_at(S_ID,ILLEGAL_INSTR);
        end
        first_commit = commits;
        fetch_valid = 0;
        target_misalign = 1;
        stop_at(S_IF_REQ,INSTR_MISALIGNED);
        target_misalign = 1;
        stop_at(S_IF_REQ,INSTR_MISALIGNED);

        // Assert reset across a real active store edge, then cancel a pending WB.
        fetch(32'h0020a023);
        step(S_ID,S_EX_MEM,OPERANDS,0,NONE);
        step(S_EX_MEM,S_MEM_WR,EXECUTE,0,NONE);
        reset_cpu();
        fetch(32'h00002083);
        step(S_ID,S_EX_MEM,OPERANDS,0,NONE);
        step(S_EX_MEM,S_MEM_RD_REQ,EXECUTE,0,NONE);
        step(S_MEM_RD_REQ,S_MEM_RD_CAPTURE,READ,0,NONE);
        reset_cpu();
        fetch(32'h00100093);
        step(S_ID,S_EX_ALU,OPERANDS,0,NONE);
        step(S_EX_ALU,S_WB_ALU,EXECUTE,0,NONE);
        reset_cpu();

        if (visited !== 20'h8ffff || commits != 53)
            $fatal(1, "RV32I coverage states=%h commits=%0d",visited,commits);
        handshake();
        handshake_probe = 1;
        fetch(32'h022081b3);
        step(S_ID,S_MDU_START,OPERANDS,0,NONE);
        step(S_MDU_START,S_MDU_WAIT,START,0,NONE);
        mdu_done = 1;
        reset_cpu();
        step(S_IF_REQ,S_IF_CAPTURE,FETCH,0,NONE);
        reset_cpu();

        // Inject all unused binary state values at the state register.
        for (integer code = 20; code < 32; code++) begin
            bad_code.bits = code[4:0];
            #1;
            force dut.state = injected_value;
            #1;
            if ({state,next_state,effects,retire_valid,fault_event} !==
                {bad_code.bits,S_FAULT,12'b0,1'b0,INTERNAL_STATE})
                $fatal(1, "Illegal state did not fail closed: %d",code);
            causes[INTERNAL_STATE] = 1;
            release dut.state;
            rising_edge();
            step(S_FAULT,S_FAULT,0,0,NONE);
            reset_cpu();
        end
        if (visited !== 20'hfffff || reset_seen !== 20'hfffff || causes !== 11'h7ff)
            $fatal(1, "Incomplete coverage: states=%h reset=%h causes=%h",visited,reset_seen,causes);
        $display("Checked %0d edges, %0d commits, %0d fault paths, 20 states, 12 unused codes",edges,commits,stops);
        $display("PASS: control_unit state and side-effect checks");
        $finish;
    end
endmodule
