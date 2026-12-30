`timescale 1ns/1ps

// Admit an ID consumer only if its newest producer can supply EX next cycle.
module hazard_detection (
    input  logic id_valid, uses_rs1, uses_rs2,
    input  logic [4:0] rs1, rs2,
    input  logic ex_valid, ex_reg_write, ex_load,
    input  logic [4:0] ex_rd,
    input  logic mem_valid, mem_reg_write, mem_load,
    input  logic [4:0] mem_rd,
    input  logic load_to_wb,
    output logic id_load_wait
);
    wire ex_writer = ex_valid && ex_reg_write && ex_rd != 0;
    wire mem_writer = mem_valid && mem_reg_write && mem_rd != 0;
    wire ex_match = (uses_rs1 && rs1 == ex_rd) || (uses_rs2 && rs2 == ex_rd);
    wire mem_match = (uses_rs1 && rs1 == mem_rd) || (uses_rs2 && rs2 == mem_rd);

    // An EX ALU writer shadows an older load only for the same destination.
    // A load moving to WB this edge will be visible to EX after the edge.
    wire newer_write = ex_writer && ex_rd == mem_rd;
    assign id_load_wait = id_valid &&
        ((ex_writer && ex_load && ex_match) ||
         (mem_writer && mem_load && mem_match && !newer_write && !load_to_wb));
endmodule
