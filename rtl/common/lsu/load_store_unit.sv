`timescale 1ns/1ps

// RV32I load extraction, store byte lanes and effective-address alignment.
module load_store_unit (
    input  logic [31:0] alu_result,
    input  logic [31:0] rs2_data,
    input  logic [2:0]  funct3,
    input  logic        mem_read,
    input  logic        mem_write,
    input  logic [31:0] dmem_rdata,
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    output logic [31:0] load_result,
    output logic        misalign
);
    logic [7:0] load_byte;
    logic [15:0] load_halfword;

    assign dmem_addr = alu_result;
    assign load_byte = dmem_rdata[{alu_result[1:0], 3'b000} +: 8];
    assign load_halfword = alu_result[1] ? dmem_rdata[31:16] : dmem_rdata[15:0];

    // Use raw decoder requests so the execution guard can observe alignment
    // before it qualifies either of the final DMEM enables.
    always @* begin
        misalign = 1'b0;
        if (mem_read ^ mem_write) begin
            case (funct3)
                3'b001: misalign = alu_result[0];     // LH, SH
                3'b010: misalign = |alu_result[1:0];  // LW, SW
                3'b101: if (mem_read) misalign = alu_result[0]; // LHU
                default: ;
            endcase
        end
    end

    always @* begin
        dmem_wdata = 32'b0;
        dmem_wstrb = 4'b0000;
        if (mem_write && !mem_read && !misalign) begin
            case (funct3)
                3'b000: begin // SB
                    dmem_wstrb = 4'b0001 << alu_result[1:0];
                    dmem_wdata = {24'b0, rs2_data[7:0]} << {alu_result[1:0], 3'b000};
                end
                3'b001: begin // SH
                    dmem_wstrb = alu_result[1] ? 4'b1100 : 4'b0011;
                    dmem_wdata = alu_result[1] ? {rs2_data[15:0], 16'b0} :
                                                {16'b0, rs2_data[15:0]};
                end
                3'b010: begin // SW
                    dmem_wstrb = 4'b1111;
                    dmem_wdata = rs2_data;
                end
                default: ;
            endcase
        end
    end

    always @* begin
        load_result = 32'b0;
        if (mem_read && !mem_write && !misalign) begin
            case (funct3)
                3'b000: load_result = {{24{load_byte[7]}}, load_byte};           // LB
                3'b001: load_result = {{16{load_halfword[15]}}, load_halfword}; // LH
                3'b010: load_result = dmem_rdata;                               // LW
                3'b100: load_result = {24'b0, load_byte};                       // LBU
                3'b101: load_result = {16'b0, load_halfword};                   // LHU
                default: ;
            endcase
        end
    end
endmodule
