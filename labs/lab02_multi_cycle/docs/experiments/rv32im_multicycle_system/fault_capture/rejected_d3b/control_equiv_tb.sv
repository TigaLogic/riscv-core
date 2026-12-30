`timescale 1ns/1ps

// Exhaust state, legality, class, rd==0 and all condition flags.
module control_equiv_tb;
    import control_pkg::*;
    decoded_t decoded;
    logic rst_n, fetch_valid, data_valid, data_misalign, target_misalign, branch_taken, mdu_busy, mdu_done;
    logic [4:0] phase;
    state_t s0, n0, s1, n1;
    ctrl_t c0, c1;
    logic r0, r1;
    fault_cause_t f0, f1;
    integer checks = 0;
    control_unit dut (.clk(1'b0), .state(s0), .next_state(n0), .ctrl(c0), .retire_valid(r0), .fault_event(f0), .*);
    control_unit_d1 old (.clk(1'b0), .state(s1), .next_state(n1), .ctrl(c1), .retire_valid(r1), .fault_event(f1), .*);
    initial begin
        for (integer v = 0; v < (1 << 19); v++) begin
            decoded = decoded_t'({$random,$random});
            {phase,decoded.instr_class,decoded.legal,rst_n,fetch_valid,data_valid,data_misalign,
             target_misalign,branch_taken,mdu_busy,mdu_done,decoded.rd[0]} = v[18:0];
            decoded.rd[4:1] = 0;
            force dut.state = state_t'(phase);
            force old.state = state_t'(phase);
            #1;
            if ({n0,c0,r0,f0} !== {n1,c1,r1,f1})
                $fatal(1,"state=%0d class=%0d legal=%b flags=%b",phase,decoded.instr_class,decoded.legal,v[8:0]);
            checks++;
        end
        $display("PASS: %0d control vectors",checks);
        $finish;
    end
endmodule
