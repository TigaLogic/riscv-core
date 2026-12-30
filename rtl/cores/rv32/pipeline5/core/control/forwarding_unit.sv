`timescale 1ns/1ps

// Resolve RAW dependencies for the resident ID/EX token, even during ex_hold.
module forwarding_unit (
    input  logic clk, rst_n, flush,
    input  logic idex_valid, ex_fire,
    input  decode_pkg::id_ex_t resident,
    input  logic mem_valid, mem_reg_write, mem_read,
    input  logic [4:0] mem_rd,
    input  logic [31:0] mem_result,
    input  logic wb_valid, wb_reg_write,
    input  logic [4:0] wb_rd,
    input  logic [31:0] wb_result,
    output logic load_wait,
    output decode_pkg::id_ex_t operands
);
    wire mem_writer = mem_valid && mem_reg_write && mem_rd != 0;
    wire wb_writer = wb_valid && wb_reg_write && wb_rd != 0;
    wire active = rst_n && !flush && idex_valid;
    wire [1:0] used = {resident.uses_rs2, resident.uses_rs1};
    wire [1:0] mem_hit = {mem_rd == resident.rs2, mem_rd == resident.rs1}
                         & used & {2{active && mem_writer}};
    wire [1:0] wb_hit = {wb_rd == resident.rs2, wb_rd == resident.rs1}
                        & used & {2{active && wb_writer}};

    // A matching load owns the dependency. Its address is not a result,
    // and an older value in WB cannot satisfy this read.
    wire [1:0] blocked = mem_hit & {2{mem_read}};
    assign load_wait = |blocked;

    logic [1:0] saved;
    logic [1:0][31:0] saved_data;
    wire [1:0][31:0] original;
    wire [1:0][31:0] selected;
    assign original[0] = resident.rs1_data;
    assign original[1] = resident.rs2_data;

    for (genvar i = 0; i < 2; i++) begin : source
        wire available = !blocked[i] && (mem_hit[i] || wb_hit[i]);
        wire [31:0] latest = mem_hit[i] ? mem_result : wb_result;
        assign selected[i] = available ? latest :
                             active && saved[i] ? saved_data[i] : original[i];

        // Save only resolved bypasses. A delayed load can resolve the other
        // source later. A same-edge replacement starts with no saved values.
        always_ff @(posedge clk) begin
            if (!active || ex_fire)
                saved[i] <= 1'b0;
            else if (available) begin
                saved[i] <= 1'b1;
                saved_data[i] <= latest;
            end
        end
    end

    always @* begin
        operands = resident;
        operands.rs1_data = selected[0];
        operands.rs2_data = selected[1];
    end
endmodule
