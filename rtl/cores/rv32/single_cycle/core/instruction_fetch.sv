`timescale 1ns/1ps

// Core-side sequential fetch datapath for RV32IM single-cycle architecture.
module instruction_fetch #(
    parameter logic [31:0] RESET_VECTOR = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        fetch_en,
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    input  logic        imem_access_fault,
    output logic [31:0] instr,
    output logic        fetch_valid,
    output logic        halted
);
    logic [31:0] pc_plus4;
    logic pc_en;

    assign pc_plus4 = imem_addr + 32'd4;
    assign instr = imem_rdata;

    // The IMEM fault is independent of fetch_en. Block the update immediately
    // and latch the stop on the next rising edge.
    assign fetch_valid = fetch_en && !rst && !halted && !imem_access_fault;
    assign pc_en = fetch_valid;

    program_counter #(
        .RESET_VECTOR(RESET_VECTOR)
    ) pc_reg (
        .clk(clk),
        .rst(rst),
        .pc_en(pc_en),
        .next_pc(pc_plus4),
        .pc(imem_addr)
    );

    always_ff @(posedge clk) begin
        if (rst)
            halted <= 1'b0;
        else if (imem_access_fault)
            halted <= 1'b1;
    end
endmodule
