# RV32IM Instruction Decoder — Final Control Signal Table

The 48 instruction rows and safe illegal row use the implemented decoder packages. The RV32I controls are inherited from the validated baseline. All field outputs (opcode, funct3, funct7, rs1, rs2, rd) are extracted from the instruction word. A dash indicates a field used as an immediate or a field independent of the instruction's function.

ALU A/B, exec_sel, WB, Next PC and immediate controls refer to the corresponding constants in alu_op_pkg, imm_sel_pkg and decode_ctrl_pkg. mdu_op directly encodes the M operation from mdu_op_pkg. The register-write and memory-operation columns are decode requests; actual state updates pass through the execution guard.

| 指令 | opcode (hex) | funct3 (bin) | funct7 / 附加条件 | imm_sel | alu_op | ALU A | ALU B | exec_sel | mdu_op | WB | Next PC | reg_write | mem_read | mem_write | branch_en | ecall_req | ebreak_req | illegal_instr |
|---|---|---|---|---|---|---|---|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| LUI | 37 | — | — | U | ADD | ZERO | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| AUIPC | 17 | — | — | U | ADD | PC | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| JAL | 6F | — | — | J | ADD | RS1 | RS2 | ALU | 000 | PC_PLUS4 | JAL | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| JALR | 67 | 000 | — | I | ADD | RS1 | IMM | ALU | 000 | PC_PLUS4 | JALR | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| BEQ | 63 | 000 | — | B | ADD | RS1 | RS2 | ALU | 000 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BNE | 63 | 001 | — | B | ADD | RS1 | RS2 | ALU | 000 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BLT | 63 | 100 | — | B | ADD | RS1 | RS2 | ALU | 000 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BGE | 63 | 101 | — | B | ADD | RS1 | RS2 | ALU | 000 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BLTU | 63 | 110 | — | B | ADD | RS1 | RS2 | ALU | 000 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BGEU | 63 | 111 | — | B | ADD | RS1 | RS2 | ALU | 000 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| LB | 03 | 000 | — | I | ADD | RS1 | IMM | ALU | 000 | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LH | 03 | 001 | — | I | ADD | RS1 | IMM | ALU | 000 | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LW | 03 | 010 | — | I | ADD | RS1 | IMM | ALU | 000 | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LBU | 03 | 100 | — | I | ADD | RS1 | IMM | ALU | 000 | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LHU | 03 | 101 | — | I | ADD | RS1 | IMM | ALU | 000 | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| SB | 23 | 000 | — | S | ADD | RS1 | IMM | ALU | 000 | EXEC | SEQ | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| SH | 23 | 001 | — | S | ADD | RS1 | IMM | ALU | 000 | EXEC | SEQ | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| SW | 23 | 010 | — | S | ADD | RS1 | IMM | ALU | 000 | EXEC | SEQ | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| ADDI | 13 | 000 | — | I | ADD | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLTI | 13 | 010 | — | I | SLT | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLTIU | 13 | 011 | — | I | SLTU | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| XORI | 13 | 100 | — | I | XOR | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| ORI | 13 | 110 | — | I | OR | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| ANDI | 13 | 111 | — | I | AND | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLLI | 13 | 001 | 0000000 | I | SLL | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRLI | 13 | 101 | 0000000 | I | SRL | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRAI | 13 | 101 | 0100000 | I | SRA | RS1 | IMM | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| ADD | 33 | 000 | 0000000 | NONE | ADD | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SUB | 33 | 000 | 0100000 | NONE | SUB | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLL | 33 | 001 | 0000000 | NONE | SLL | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLT | 33 | 010 | 0000000 | NONE | SLT | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLTU | 33 | 011 | 0000000 | NONE | SLTU | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| XOR | 33 | 100 | 0000000 | NONE | XOR | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRL | 33 | 101 | 0000000 | NONE | SRL | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRA | 33 | 101 | 0100000 | NONE | SRA | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| OR | 33 | 110 | 0000000 | NONE | OR | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| AND | 33 | 111 | 0000000 | NONE | AND | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| FENCE | 0F | 000 | 兼容保留字段 | NONE | ADD | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| ECALL | 73 | 000 | 0x00000073（exact） | NONE | ADD | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| EBREAK | 73 | 000 | 0x00100073（exact） | NONE | ADD | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| MUL | 33 | 000 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 000 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| MULH | 33 | 001 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 001 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| MULHSU | 33 | 010 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 010 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| MULHU | 33 | 011 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 011 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| DIV | 33 | 100 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 100 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| DIVU | 33 | 101 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 101 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| REM | 33 | 110 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 110 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| REMU | 33 | 111 | 0000001 | NONE | ADD | RS1 | RS2 | MDU | 111 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| Illegal | — | — | 不支持的编码 | NONE | ADD | RS1 | RS2 | ALU | 000 | EXEC | SEQ | 0 | 0 | 0 | 0 | 0 | 0 | 1 |

- SLLI, SRLI and SRAI enforce the fixed funct7 fields; ordinary I-type arithmetic treats those instruction bits as part of the immediate.
- The independent branch comparator resolves conditional branches. JAL and taken branches use PC+imm, JALR uses the raw ALU result with bit 0 cleared, and sequential PC uses PC+4.
- FENCE with funct3=000 completes sequentially. CSR, FENCE.I, other reserved encodings and unsupported extensions use the safe Illegal row.
- ECALL/EBREAK issue the independent stop requests. The execution guard suppresses writes for faults/stops and writes to x0.
- LSU and JALR always receive alu_result. WB_EXEC selects the ALU or MDU result according to exec_sel.
- Division by zero and signed division overflow commit the architectural MDU results normally.

[RTL specification](rv32im_core.md) · [RV32I baseline table](instruction_decoder_control_table.md)
