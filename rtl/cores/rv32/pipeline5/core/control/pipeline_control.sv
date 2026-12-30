`timescale 1ns/1ps

// Four elastic boundaries. Each stage returns ready only when it consumes
// its input. ID and EX can wait locally while older instructions drain.
module pipeline_control (
    input  logic clk, rst_n, stop,
    input  logic id_hold, ex_hold,

    input  logic fetch_valid,
    output logic fetch_ready,
    input  logic [31:0] fetch_pc, fetch_instr,
    input  logic fetch_error,
    output logic id_valid,
    input  logic id_ready,
    output logic [31:0] id_pc, id_instr,
    output logic id_error,

    input  logic decode_valid,
    output logic decode_ready,
    input  decode_pkg::id_ex_t decoded,
    output logic ex_valid,
    input  logic ex_ready,
    output decode_pkg::id_ex_t operands,

    input  logic execute_valid,
    output logic execute_ready,
    input  execute_pkg::ex_mem_t executed,
    output logic mem_valid,
    input  logic mem_ready,
    output execute_pkg::ex_mem_t operation,

    input  logic memory_valid,
    output logic memory_ready,
    input  memory_pkg::mem_wb_t completed,
    output logic wb_valid,
    input  logic wb_ready,
    output memory_pkg::mem_wb_t commit
);
    import decode_pkg::id_ex_t;
    import execute_pkg::ex_mem_t;
    import memory_pkg::mem_wb_t;

    logic ifid_valid, idex_valid, slot_ready;
    id_ex_t resident;
    logic load_wait, id_load_wait, idex_ready;
    wire ex_blocked = ex_hold || load_wait;

    // A held source cannot be consumed, even if its destination is empty.
    pipeline_register #(.WIDTH(65)) if_id (
        .clk(clk), .rst_n(rst_n), .flush(stop),
        .in_valid(fetch_valid), .in_ready(fetch_ready),
        .in_data({fetch_pc,fetch_instr,fetch_error}),
        .out_valid(ifid_valid), .out_ready(id_ready && !id_hold),
        .out_data({id_pc,id_instr,id_error})
    );
    assign id_valid = ifid_valid && !id_hold;

    // Decode must remain visible while blocked: its source-use flags depend
    // on id_valid. Apply the interlock to both sides of the ID/EX enqueue.
    hazard_detection hazards (
        .id_valid(decode_valid), .uses_rs1(decoded.uses_rs1), .uses_rs2(decoded.uses_rs2),
        .rs1(decoded.rs1), .rs2(decoded.rs2),
        .ex_valid(idex_valid), .ex_reg_write(resident.reg_write),
        .ex_load(resident.mem_read), .ex_rd(resident.rd),
        .mem_valid(mem_valid), .mem_reg_write(operation.reg_write),
        .mem_load(operation.mem_read), .mem_rd(operation.rd),
        .load_to_wb(memory_valid && memory_ready && completed.reg_write),
        .id_load_wait(id_load_wait)
    );
    assign decode_ready = idex_ready && !id_load_wait;

    pipeline_register #(.WIDTH($bits(id_ex_t))) id_ex (
        .clk(clk), .rst_n(rst_n), .flush(stop),
        .in_valid(decode_valid && !id_load_wait), .in_ready(idex_ready), .in_data(decoded),
        .out_valid(idex_valid), .out_ready(ex_ready && !ex_blocked), .out_data(resident)
    );
    assign ex_valid = idex_valid && !ex_blocked;

    forwarding_unit forwarding (
        .clk(clk), .rst_n(rst_n), .flush(stop),
        .idex_valid(idex_valid), .ex_fire(ex_valid && ex_ready), .resident(resident),
        .mem_valid(mem_valid), .mem_reg_write(operation.reg_write), .mem_read(operation.mem_read),
        .mem_rd(operation.rd), .mem_result(operation.result),
        .wb_valid(wb_valid), .wb_reg_write(commit.reg_write),
        .wb_rd(commit.rd), .wb_result(commit.result),
        .load_wait(load_wait), .operands(operands)
    );

    // WB stop cancels EX/MEM combinationally, before MEM can present a request.
    pipeline_register #(.WIDTH($bits(ex_mem_t))) ex_mem (
        .clk(clk), .rst_n(rst_n), .flush(stop),
        .in_valid(execute_valid), .in_ready(execute_ready), .in_data(executed),
        .out_valid(mem_valid), .out_ready(mem_ready), .out_data(operation)
    );

    // Never flush the slot that generated stop. Only block its replacement.
    pipeline_register #(.WIDTH($bits(mem_wb_t))) mem_wb (
        .clk(clk), .rst_n(rst_n), .flush(1'b0),
        .in_valid(memory_valid && !stop), .in_ready(slot_ready), .in_data(completed),
        .out_valid(wb_valid), .out_ready(wb_ready), .out_data(commit)
    );
    assign memory_ready = slot_ready && !stop;
endmodule
