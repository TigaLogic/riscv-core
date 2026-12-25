`timescale 1ns/1ps

// Icarus-only 50 MHz model. XSim uses the generated Clocking Wizard.
module pynq_z2_multicycle_clk_wiz (
    input logic clk_in1,
    output logic clk_out1 = 1'b0,
    output logic locked = 1'b0
);
    integer count = 0;
    always #10 clk_out1 = !clk_out1;
    always @(posedge clk_in1) begin
        if (count < 40) count <= count + 1;
        else locked <= 1'b1;
    end
endmodule
