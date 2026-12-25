`timescale 1ns/1ps

// Compare every Core output, on every cycle, with the committed D1 version.
module lockstep_tb;
    import control_pkg::*;
    logic clk = 0, rst_n = 0;
    logic [31:0] imem_rdata = 0, dmem_rdata = 0;
    wire [1:0] imem_en, dmem_en;
    wire [31:0] imem_addr [0:1];
    wire [31:0] dmem_addr [0:1];
    wire [31:0] dmem_wdata [0:1];
    wire [3:0] dmem_wstrb [0:1];
    fault_t fault_new, fault_old;
    debug_t debug_new, debug_old;
    retire_t retire_new, retire_old;
    integer seed = 32'h0d3, cycles = 0, commits = 0, runs = 0;
    integer causes [0:15];

    rv32im_multicycle_core #(.ENABLE_M(1)) dut (
        .clk(clk), .rst_n(rst_n), .imem_en(imem_en[0]), .imem_addr(imem_addr[0]),
        .imem_rdata(imem_rdata), .dmem_en(dmem_en[0]), .dmem_addr(dmem_addr[0]),
        .dmem_wdata(dmem_wdata[0]), .dmem_wstrb(dmem_wstrb[0]), .dmem_rdata(dmem_rdata),
        .fault_info(fault_new), .debug_info(debug_new), .retire(retire_new));
    rv32im_multicycle_core_d1 #(.ENABLE_M(1)) reference_core (
        .clk(clk), .rst_n(rst_n), .imem_en(imem_en[1]), .imem_addr(imem_addr[1]),
        .imem_rdata(imem_rdata), .dmem_en(dmem_en[1]), .dmem_addr(dmem_addr[1]),
        .dmem_wdata(dmem_wdata[1]), .dmem_wstrb(dmem_wstrb[1]), .dmem_rdata(dmem_rdata),
        .fault_info(fault_old), .debug_info(debug_old), .retire(retire_old));

    function automatic logic [31:0] instruction();
        logic [31:0] w;
        w = $random(seed);
        w[19:18] = 0; // mostly x0-x7 as bases
        case ($urandom_range(0,15))
            0,1: w[6:0] = 7'b0010011;
            2,3: begin w[6:0] = 7'b0110011; w[31:25] = $urandom_range(0,1); end
            4,5: begin w[6:0] = 7'b0000011; w[31:23] = {9{w[31]}}; end
            6,7: begin w[6:0] = 7'b0100011; w[31:28] = {4{w[31]}}; end
            8,9: begin w[6:0] = 7'b1100011; if ($urandom_range(0,3)) w[8] = 0; end
            10: begin w[6:0] = 7'b1101111; if ($urandom_range(0,3)) w[21] = 0; w[31] = 0; w[19:12] = 0; end
            11: begin w[6:0] = 7'b1100111; w[14:12] = 0; end
            12: w[6:0] = 7'b0110111;
            13: w[6:0] = 7'b0010111;
            14: w = 32'h0000000f;
            15: if ($urandom_range(0,3) == 0) w = $urandom_range(0,1) ? 32'h73 : 32'h00100073;
        endcase
        return w;
    endfunction

    always @(posedge clk) begin
        if (imem_en[0]) imem_rdata <= instruction();
        if (dmem_en[0]) dmem_rdata <= $random(seed);
    end
    always #5 clk = ~clk;

    initial begin
        for (integer i = 0; i < 16; i++) causes[i] = 0;
        for (integer r = 0; r < 6000; r++) begin
            @(negedge clk);
            rst_n = 0;
            for (integer i = 1; i < 32; i++) begin
                logic [31:0] v;
                v = $random(seed);
                case ($urandom_range(0,3))
                    0: v = 32'h10000 + (v & 32'h7fff);
                    1: v = 32'h17ff0 + (v & 32'h1f);
                    2: v = v & 32'h7ffc;
                    default: ;
                endcase
                dut.dp.rf.regs[i] = v;
                reference_core.dp.rf.regs[i] = v;
            end
            @(negedge clk);
            rst_n = 1;
            for (integer n = 0; n < 400; n++) begin
                #1;
                if ({imem_en[0],imem_addr[0],dmem_en[0],dmem_addr[0],dmem_wdata[0],dmem_wstrb[0],
                     fault_new,debug_new,retire_new} !==
                    {imem_en[1],imem_addr[1],dmem_en[1],dmem_addr[1],dmem_wdata[1],dmem_wstrb[1],
                     fault_old,debug_old,retire_old} ||
                    dut.ctrl !== reference_core.ctrl || dut.fault_event !== reference_core.fault_event)
                    $fatal(1,"run %0d cycle %0d state %0d instr %h",r,n,debug_old.debug_state,debug_old.debug_instr);
                cycles++;
                if (retire_new.retire_valid) commits++;
                if (fault_new.fault && n > 0 && $urandom_range(0,2) == 0) n = 400;
                @(negedge clk);
                // Cancel some programs in an arbitrary phase.
                if ($urandom_range(0,499) == 0) n = 400;
            end
            #1 causes[fault_new.fault_cause]++;
            runs++;
        end
        $display("LOCKSTEP runs=%0d cycles=%0d commits=%0d",runs,cycles,commits);
        for (integer i = 0; i < 16; i++) if (causes[i]) $display("  cause %0d: %0d",i,causes[i]);
        $display("PASS: lockstep");
        $finish;
    end
endmodule
