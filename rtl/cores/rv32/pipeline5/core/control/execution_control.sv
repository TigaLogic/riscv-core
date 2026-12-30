`timescale 1ns/1ps

// Holds an M instruction in ID/EX from its single MDU request until the
// result enters EX/MEM. MEM and WB drain meanwhile. Others pass through.
module execution_control (
    input  logic clk, rst_n, cancel,

    // ID/EX slot
    input  logic slot_valid,
    output logic slot_ready,
    input  logic mdu_en,

    // Combinational execute stage. stage_ready follows EX/MEM.
    output logic stage_valid,
    input  logic stage_ready,
    input  execute_pkg::ex_mem_t computed,
    output execute_pkg::ex_mem_t executed,

    output logic mdu_req_valid,
    input  logic mdu_req_ready,
    input  logic mdu_rsp_valid,
    output logic mdu_rsp_ready,
    input  logic [31:0] mdu_result
);
    logic issued;
    wire active = rst_n && !cancel;
    wire complete = !mdu_en || (issued && mdu_rsp_valid);

    assign stage_valid = slot_valid && complete;
    assign slot_ready = stage_ready && complete;
    assign mdu_req_valid = active && slot_valid && mdu_en && !issued;
    assign mdu_rsp_ready = active && slot_valid && issued && stage_ready;

    always_ff @(posedge clk) begin
        if (!active)
            issued <= 1'b0;
        else if (mdu_req_valid && mdu_req_ready)
            issued <= 1'b1;
        else if (mdu_rsp_valid && mdu_rsp_ready)
            issued <= 1'b0;
    end

    always @* begin
        executed = computed;
        if (mdu_en)
            executed.result = mdu_result;
    end
endmodule
