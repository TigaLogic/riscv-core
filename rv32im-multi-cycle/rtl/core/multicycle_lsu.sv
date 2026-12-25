`timescale 1ns/1ps

module multicycle_lsu (
    input  control_pkg::decoded_t decoded,
    input  control_pkg::state_t state,
    input  logic [31:0] alu_result, aluout, b, mdr,
    input  logic        write_allowed,
    output logic [31:0] dmem_addr, dmem_wdata, load_result,
    output logic [3:0]  dmem_wstrb, load_mask,
    output logic        data_misalign
);
    import control_pkg::*;

    logic is_load, is_store;
    logic [31:0] address, lane_data, extracted;
    logic [3:0] lanes;

    // Alignment must not depend on the permission it helps determine.
    assign address = (state == S_EX_MEM) ? alu_result : aluout;
    assign is_load = decoded.legal && decoded.instr_class == CLASS_LOAD;
    assign is_store = decoded.legal && decoded.instr_class == CLASS_STORE;

    load_store_unit lanes_unit (
        .alu_result(address), .rs2_data(b), .funct3(decoded.funct3),
        .mem_read(is_load), .mem_write(is_store), .dmem_rdata(mdr),
        .dmem_addr(dmem_addr), .dmem_wdata(lane_data), .dmem_wstrb(lanes),
        .load_result(extracted), .misalign(data_misalign)
    );

    // write_allowed includes the final reset, fault and access guards.
    assign dmem_wstrb = (state == S_MEM_WR && write_allowed) ? lanes : 4'b0;
    assign dmem_wdata = (|dmem_wstrb) ? lane_data : 32'b0;
    assign load_result = (state == S_WB_LOAD) ? extracted : 32'b0;

    // The read mask describes a retiring load, not a new bus transaction.
    always @* begin
        load_mask = 4'b0;
        if (state == S_WB_LOAD && is_load && !data_misalign) begin
            case (decoded.funct3)
                3'b000, 3'b100: load_mask = 4'b0001 << aluout[1:0];
                3'b001, 3'b101: load_mask = aluout[1] ? 4'b1100 : 4'b0011;
                3'b010: load_mask = 4'b1111;
                default: ;
            endcase
        end
    end
endmodule
