`timescale 1ns/1ps

// RV32IM integer register file: two asynchronous reads, one synchronous write.
module register_file (
    input  logic        clk,
    input  logic        reg_write,
    input  logic [4:0]  rs1,
    input  logic [4:0]  rs2,
    input  logic [4:0]  rd,
    input  logic [31:0] wb_data,
    output logic [31:0] rs1_data,
    output logic [31:0] rs2_data
);
    logic [31:0] regs [0:31];

    // Architectural x0 is hardwired to zero. The ordinary registers have
    // no initialization or bulk-reset logic.
    always_ff @(posedge clk) begin
        if (reg_write && (rd != 5'd0))
            regs[rd] <= wb_data;
    end

    assign rs1_data = (rs1 == 5'd0) ? 32'h0000_0000 : regs[rs1];
    assign rs2_data = (rs2 == 5'd0) ? 32'h0000_0000 : regs[rs2];
endmodule
