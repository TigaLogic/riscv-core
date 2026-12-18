`timescale 1ns/1ps

module immediate_generator_tb;
    import imm_sel_pkg::*;

    logic [31:0] instr = 32'h0000_0000;
    logic [2:0] imm_sel = IMM_NONE;
    logic [31:0] imm;
    integer checks = 0;

    immediate_generator dut (
        .instr(instr),
        .imm_sel(imm_sel),
        .imm(imm)
    );

    task automatic check_imm(
        input logic [2:0]  selector,
        input logic [31:0] instruction_word,
        input logic [31:0] expected,
        input string       description
    );
        instr = instruction_word;
        imm_sel = selector;
        #1;
        if (imm !== expected)
            $fatal(1, "%s: instr=%h sel=%b expected=%h got=%h",
                   description, instr, imm_sel, expected, imm);
        checks = checks + 1;
        $display("PASS %03d: %s (sel=%b instr=%h imm=%h)",
                 checks, description, imm_sel, instr, imm);
        // Keep the sampled state distinct from the following stimulus.
        #1;
    endtask

    // Fill an instruction from an unextended immediate field. Unrelated
    // instruction bits are retained to exercise field isolation.
    function automatic logic [31:0] encode_immediate(
        input logic [2:0]  selector,
        input logic [31:0] value,
        input logic [31:0] background
    );
        logic [31:0] encoded;
        encoded = background;
        case (selector)
            IMM_I: encoded[31:20] = value[11:0];
            IMM_S: begin
                encoded[31:25] = value[11:5];
                encoded[11:7] = value[4:0];
            end
            IMM_B: begin
                encoded[31] = value[12];
                encoded[30:25] = value[10:5];
                encoded[11:8] = value[4:1];
                encoded[7] = value[11];
            end
            IMM_U: encoded[31:12] = value[31:12];
            IMM_J: begin
                encoded[31] = value[20];
                encoded[30:21] = value[10:1];
                encoded[20] = value[11];
                encoded[19:12] = value[19:12];
            end
            default: encoded = background;
        endcase
        return encoded;
    endfunction

    // Reference sign extension using signed arithmetic rather than the
    // RTL's concatenation-based implementation.
    function automatic logic [31:0] sign_extend(
        input logic [31:0] value,
        input integer width
    );
        return $signed(value << (32 - width)) >>> (32 - width);
    endfunction

    task automatic check_field_patterns(
        input logic [2:0] selector,
        input integer width,
        input integer lowest_bit,
        input string format_name
    );
        logic [31:0] field_mask, bit_mask, value;
        field_mask = (32'hFFFF_FFFF >> (32 - width)) &
                     (32'hFFFF_FFFF << lowest_bit);
        for (integer bit_index = lowest_bit; bit_index < width; bit_index = bit_index + 1) begin
            bit_mask = 32'd1 << bit_index;
            check_imm(selector, encode_immediate(selector, bit_mask, 32'hFFFF_FFFF),
                      sign_extend(bit_mask, width),
                      $sformatf("%s walking one bit %0d", format_name, bit_index));
            value = field_mask & ~bit_mask;
            check_imm(selector, encode_immediate(selector, value, 32'h0000_0000),
                      sign_extend(value, width),
                      $sformatf("%s walking zero bit %0d", format_name, bit_index));
        end
    endtask

    initial begin
        #1000;
        $fatal(1, "Immediate generator testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("immediate_generator_tb.vcd");
            $dumpvars(0, immediate_generator_tb);
        end

        // Fix the shared control ABI for the future decoder.
        if ({IMM_NONE, IMM_I, IMM_S, IMM_B, IMM_U, IMM_J} !==
            {3'd0, 3'd1, 3'd2, 3'd3, 3'd4, 3'd5})
            $fatal(1, "Unexpected immediate-select encoding");

        // Directed instruction words and independent expected constants.
        check_imm(IMM_I, 32'h0000_0093, 32'h0000_0000, "ADDI zero");
        check_imm(IMM_I, 32'h0050_0093, 32'h0000_0005, "ADDI +5");
        check_imm(IMM_I, 32'h7FF0_0093, 32'h0000_07FF, "ADDI max");
        check_imm(IMM_I, 32'h8000_0093, 32'hFFFF_F800, "ADDI min");
        check_imm(IMM_I, 32'hFFF0_0093, 32'hFFFF_FFFF, "ADDI -1");
        check_imm(IMM_I, 32'h00C1_2083, 32'h0000_000C, "LW +12");
        check_imm(IMM_I, 32'hFF81_2083, 32'hFFFF_FFF8, "LW -8");
        check_imm(IMM_I, 32'hFFC1_00E7, 32'hFFFF_FFFC, "JALR -4");
        check_imm(IMM_I, 32'h4071_5093, 32'h0000_0407, "SRAI encoded field");
        check_imm(IMM_I, 32'h01F1_1093, 32'h0000_001F, "SLLI +31");

        check_imm(IMM_S, 32'h0031_2023, 32'h0000_0000, "SW zero");
        check_imm(IMM_S, 32'h7E31_2FA3, 32'h0000_07FF, "SW max");
        check_imm(IMM_S, 32'h8031_2023, 32'hFFFF_F800, "SW min");
        check_imm(IMM_S, 32'hFE31_2FA3, 32'hFFFF_FFFF, "SW -1");
        check_imm(IMM_S, 32'h1231_12A3, 32'h0000_0125, "SH mixed");
        check_imm(IMM_S, 32'hFA31_0FA3, 32'hFFFF_FFBF, "SB -65");

        check_imm(IMM_B, 32'h0020_8063, 32'h0000_0000, "BEQ zero");
        check_imm(IMM_B, 32'h0020_8163, 32'h0000_0002, "BEQ +2");
        check_imm(IMM_B, 32'h7E20_8FE3, 32'h0000_0FFE, "BEQ max");
        check_imm(IMM_B, 32'h8020_8063, 32'hFFFF_F000, "BEQ min");
        check_imm(IMM_B, 32'hFE20_8FE3, 32'hFFFF_FFFE, "BEQ -2");
        check_imm(IMM_B, 32'h0020_90E3, 32'h0000_0800, "BNE +2048");
        check_imm(IMM_B, 32'h5A20_C563, 32'h0000_05AA, "BLT mixed");
        check_imm(IMM_B, 32'hBA20_D5E3, 32'hFFFF_FBAA, "BGE mixed negative");

        check_imm(IMM_U, 32'h0000_00B7, 32'h0000_0000, "LUI zero");
        check_imm(IMM_U, 32'h1234_50B7, 32'h1234_5000, "LUI mixed");
        check_imm(IMM_U, 32'h7FFF_F0B7, 32'h7FFF_F000, "LUI max positive");
        check_imm(IMM_U, 32'h8000_00B7, 32'h8000_0000, "LUI min signed");
        check_imm(IMM_U, 32'hFFFF_F0B7, 32'hFFFF_F000, "LUI all ones");
        check_imm(IMM_U, 32'h89AB_C117, 32'h89AB_C000, "AUIPC mixed");

        check_imm(IMM_J, 32'h0000_00EF, 32'h0000_0000, "JAL zero");
        check_imm(IMM_J, 32'h0020_00EF, 32'h0000_0002, "JAL +2");
        check_imm(IMM_J, 32'h7FFF_F0EF, 32'h000F_FFFE, "JAL max");
        check_imm(IMM_J, 32'h8000_00EF, 32'hFFF0_0000, "JAL min");
        check_imm(IMM_J, 32'hFFFF_F0EF, 32'hFFFF_FFFE, "JAL -2");
        check_imm(IMM_J, 32'h0010_00EF, 32'h0000_0800, "JAL bit11");
        check_imm(IMM_J, 32'h0008_00EF, 32'h0008_0000, "JAL bit19");
        check_imm(IMM_J, 32'hCDFA_B0EF, 32'hFFFA_BCDE, "JAL mixed negative");

        // Both polarities of each actual immediate bit, including the sign.
        check_field_patterns(IMM_I, 12, 0, "I");
        check_field_patterns(IMM_S, 12, 0, "S");
        check_field_patterns(IMM_B, 13, 1, "B");
        check_field_patterns(IMM_U, 32, 12, "U");
        check_field_patterns(IMM_J, 21, 1, "J");

        // The external decoder selects the field interpretation. Changing
        // only the select must update the combinational output.
        check_imm(IMM_I, 32'hD3A5_6F81, 32'hFFFF_FD3A, "same instruction I");
        check_imm(IMM_S, 32'hD3A5_6F81, 32'hFFFF_FD3F, "same instruction S");
        check_imm(IMM_B, 32'hD3A5_6F81, 32'hFFFF_FD3E, "same instruction B");
        check_imm(IMM_U, 32'hD3A5_6F81, 32'hD3A5_6000, "same instruction U");
        check_imm(IMM_J, 32'hD3A5_6F81, 32'hFFF5_653A, "same instruction J");
        check_imm(IMM_NONE, 32'hD3A5_6F81, 32'h0000_0000, "same instruction NONE");
        check_imm(3'd6, 32'hD3A5_6F81, 32'h0000_0000, "reserved select 6");
        check_imm(3'd7, 32'hD3A5_6F81, 32'h0000_0000, "reserved select 7");
        check_imm(IMM_NONE, 32'hFFFF_FFFF, 32'h0000_0000, "NONE with all ones");
        check_imm(3'd6, 32'hFFFF_FFFF, 32'h0000_0000, "reserved 6 with all ones");
        check_imm(3'd7, 32'hFFFF_FFFF, 32'h0000_0000, "reserved 7 with all ones");
        check_imm(3'bx01, 32'hFFFF_FFFF, 32'h0000_0000, "unknown select bit");
        check_imm(3'b1z0, 32'hFFFF_FFFF, 32'h0000_0000, "high impedance select bit");
        check_imm(3'bxxx, 32'hFFFF_FFFF, 32'h0000_0000, "all unknown select");
        check_imm(IMM_I, 32'h0050_0093, 32'h0000_0005, "valid select after undefined value");

        if (checks != 205)
            $fatal(1, "Expected 205 checks, executed %0d", checks);
        $display("PASS: all %0d immediate generator checks passed.", checks);
        $finish;
    end
endmodule
