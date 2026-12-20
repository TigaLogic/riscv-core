`timescale 1ns/1ps

// Icarus-only functional model. XSim uses the actual generated Wizard IP.
module pynq_z2_clk_wiz (
    input  logic clk_in1,
    input  logic reset,
    output logic clk_out1 = 1'b0,
    output logic locked = 1'b0
);
    integer lock_count = 0;
    always #50 clk_out1 = !clk_out1;
    always @(posedge clk_in1 or posedge reset) begin
        if (reset) begin
            locked <= 1'b0;
            lock_count <= 0;
        end else if (!locked) begin
            lock_count <= lock_count + 1;
            if (lock_count == 7)
                locked <= 1'b1;
        end
    end
endmodule
