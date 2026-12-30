# Instruction Decoder & Control Unit（指令译码与控制单元）

## Scope

The combinational instruction_decoder implements the 40 base RV32I instruction mnemonics for RV32IM Single-Cycle Architecture v0.1. It extracts instruction fields and generates the decoded datapath requests. The core's execution guard, address checks, branch comparator, next-PC multiplexer, and architectural state updates are separate logic.

Supported instruction encodings follow the [RV32I instruction set](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) and [instruction listings](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv-32-64g.html). All control outputs are listed in the [Control Signal Table](instruction_decoder_control_table.md).

## Interface

Module: `rtl/common/decoder/instruction_decoder.sv`. The module uses only the instruction word as input and produces combinational outputs.

| Name | Direction / type | Meaning |
|---|---|---|
| instr | Input [31:0] | Fetched 32-bit instruction |
| opcode | Output [6:0] | instr[6:0] |
| rd | Output [4:0] | instr[11:7], destination index |
| funct3 | Output [2:0] | instr[14:12], also forwarded to the LSU and branch comparator |
| rs1 | Output [4:0] | instr[19:15], first source index |
| rs2 | Output [4:0] | instr[24:20], second source index |
| funct7 | Output [6:0] | instr[31:25] |
| alu_op | Output [3:0] | Integer ALU operation from alu_op_pkg |
| imm_sel | Output [2:0] | Immediate format from imm_sel_pkg |
| alu_src_a | Output [1:0] | Operand A multiplexer selection |
| alu_src_b | Output | Operand B multiplexer selection |
| exec_sel | Output | Execute-result multiplexer selection |
| wb_sel | Output [1:0] | Write-back source |
| next_pc_sel | Output [1:0] | Sequential, conditional branch, JAL or JALR next-PC control |
| branch_en | Output | Enable external branch comparison |
| reg_write | Output | Decoded register write request |
| mem_read | Output | Decoded load request |
| mem_write | Output | Decoded store request |
| illegal_instr | Output | Unsupported or illegal encoding |
| ecall_req | Output | Independent ECALL stop request |
| ebreak_req | Output | Independent EBREAK stop request |

The raw field outputs always reflect the corresponding bits of instr, even for instruction formats that use some positions as immediates. Control outputs determine which fields the downstream datapath consumes. funct3 supplies the LSU's access size/sign selection and the branch comparator's condition selection.

## Shared control encodings

The decoder imports the existing `alu_op_pkg` and `imm_sel_pkg` without changing their numerical values. New datapath multiplexer controls are defined once in `rtl/common/packages/decode_ctrl_pkg.sv`.

| Signal | Encoding | Symbol | Meaning |
|---|---:|---|---|
| alu_src_a | 0 | ALU_SRC_A_RS1 | rs1_data |
| | 1 | ALU_SRC_A_PC | Current PC |
| | 2 | ALU_SRC_A_ZERO | Constant zero |
| alu_src_b | 0 | ALU_SRC_B_RS2 | rs2_data |
| | 1 | ALU_SRC_B_IMM | imm |
| exec_sel | 0 | EXEC_ALU | ALU result |
| | 1 | EXEC_MDU | Reserved for future MDU |
| wb_sel | 0 | WB_EXEC | Execute result |
| | 1 | WB_LOAD | LSU load result |
| | 2 | WB_PC_PLUS4 | PC+4 |
| next_pc_sel | 0 | NEXT_PC_SEQ | PC+4 |
| | 1 | NEXT_PC_BRANCH | Conditional PC+imm when the comparator reports taken, otherwise PC+4 |
| | 2 | NEXT_PC_JAL | PC+imm |
| | 3 | NEXT_PC_JALR | alu_result with bit 0 cleared |

The decoder always selects EXEC_ALU in this RV32I-only implementation. A future MDU operation encoding belongs to the later MDU development.

## Decode and legality rules

- LUI uses zero + U-immediate; AUIPC uses PC + U-immediate. JAL uses the separate PC+imm target datapath and links with PC+4.
- JALR requires funct3=000 and selects rs1 + I-immediate as the ALU target; the next-PC logic clears target bit 0.
- The six branch conditions use B-immediate and the branch comparator's funct3. funct3=010 or 011 is illegal.
- LB, LH, LW, LBU and LHU use rs1 + I-immediate and select the LSU load result for write-back. SB, SH and SW use rs1 + S-immediate and assert only mem_write. Other funct3 values in these opcode classes are illegal.
- OP accepts precisely the ten base integer funct7/funct3 pairs. funct7=0000001 (RV32M) and other unassigned pairs are illegal.
- Non-shift OP-IMM operations use the entire signed I-immediate. SLLI requires funct7=0000000; SRLI requires funct7=0000000 and SRAI requires funct7=0100000. Other shift encodings are illegal.
- FENCE requires opcode 0001111 and funct3=000. The local, single-hart in-order memory model already orders accesses, so FENCE completes with sequential PC and no register or memory request. The base ISA permits ignoring reserved FENCE fields, including rs1/rd and mode/predecessor/successor configurations. FENCE.I (funct3=001) belongs to a separate extension and is unsupported.
- ECALL and EBREAK require the exact words 0x00000073 and 0x00100073, respectively. They assert their own stop request with illegal_instr deasserted, and no writes. CSR, privileged SYSTEM encodings and other opcode classes are unsupported.

The register write request expresses decoded intent even when rd=0. The existing register file blocks x0 writes, and v0.1 further qualifies the actual write with `rf_we = execute_en && reg_write && (rd != 0)`. The decoded memory requests likewise require the external execution guard before reaching DMEM.

All illegal encodings retain the safe default controls listed in the control table: ALU_ADD, IMM_NONE, rs1/rs2 operands, EXEC_ALU, WB_EXEC, NEXT_PC_SEQ, illegal_instr=1, and all write/read/branch/stop requests zero. The execution guard uses illegal_instr and the two stop requests to hold the PC and prevent architectural state changes. There is no FSM, clock, reset or latch in the decoder.

## Verification

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_decoder_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_decoder_xsim.sh
bash scripts/synthesis/single_cycle/run_decoder_synth.sh
```

Compile alu_op_pkg.sv, imm_sel_pkg.sv and decode_ctrl_pkg.sv before instruction_decoder.sv. The self-checking testbench verifies all 40 instruction mnemonics, legal FENCE variants and HINT behavior, every funct7/funct3 pair for OP and OP-IMM, every funct3 of the other restricted opcode classes, each unsupported opcode, and malformed ECALL/EBREAK encodings. Each sample compares every control output and the raw fields; illegal instruction checks also assert that all side-effect requests are cleared.

Independent synthesis targets xc7z020clg400-1. See the [verification record](../experiments/instruction_decoder/verification.md).
