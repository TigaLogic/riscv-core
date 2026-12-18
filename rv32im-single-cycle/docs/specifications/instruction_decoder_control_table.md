# Instruction Decoder — Control Signal Table（控制信号表）

本表记录 RV32I 的 40 条基础指令及非法编码的完整控制输出。每行与实际验证通过的前 40 项定向用例对应。编码列中的 — 表示相应指令位属于立即数或无需作为功能字段校验。

控制符号与 alu_op_pkg、imm_sel_pkg、decode_ctrl_pkg 对应。所有行的 exec_sel 固定为 EXEC_ALU（0）。opcode、funct3、funct7、rs1、rs2、rd 始终直接提取自指令字，其中 funct3 供 LSU 和分支比较器使用。

ALU A/B 列取值 RS1、PC、ZERO 和 RS2、IMM 分别对应 ALU_SRC_A_*、ALU_SRC_B_*；WB 对应 WB_*；Next PC 对应 NEXT_PC_*。寄存器写入请求由外部执行门控和 x0 保护进一步限定。

| 指令 | opcode (hex) | funct3 (bin) | funct7 / 附加条件 | imm_sel | alu_op | ALU A | ALU B | WB | Next PC | reg_write | mem_read | mem_write | branch_en | ecall_req | ebreak_req | illegal_instr |
|---|---|---|---|---|---|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| LUI | 37 | — | — | U | ADD | ZERO | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| AUIPC | 17 | — | — | U | ADD | PC | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| JAL | 6F | — | — | J | ADD | RS1 | RS2 | PC_PLUS4 | JAL | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| JALR | 67 | 000 | — | I | ADD | RS1 | IMM | PC_PLUS4 | JALR | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| BEQ | 63 | 000 | — | B | ADD | RS1 | RS2 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BNE | 63 | 001 | — | B | ADD | RS1 | RS2 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BLT | 63 | 100 | — | B | ADD | RS1 | RS2 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BGE | 63 | 101 | — | B | ADD | RS1 | RS2 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BLTU | 63 | 110 | — | B | ADD | RS1 | RS2 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| BGEU | 63 | 111 | — | B | ADD | RS1 | RS2 | EXEC | BRANCH | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| LB | 03 | 000 | — | I | ADD | RS1 | IMM | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LH | 03 | 001 | — | I | ADD | RS1 | IMM | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LW | 03 | 010 | — | I | ADD | RS1 | IMM | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LBU | 03 | 100 | — | I | ADD | RS1 | IMM | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| LHU | 03 | 101 | — | I | ADD | RS1 | IMM | LOAD | SEQ | 1 | 1 | 0 | 0 | 0 | 0 | 0 |
| SB | 23 | 000 | — | S | ADD | RS1 | IMM | EXEC | SEQ | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| SH | 23 | 001 | — | S | ADD | RS1 | IMM | EXEC | SEQ | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| SW | 23 | 010 | — | S | ADD | RS1 | IMM | EXEC | SEQ | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| ADDI | 13 | 000 | — | I | ADD | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLTI | 13 | 010 | — | I | SLT | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLTIU | 13 | 011 | — | I | SLTU | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| XORI | 13 | 100 | — | I | XOR | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| ORI | 13 | 110 | — | I | OR | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| ANDI | 13 | 111 | — | I | AND | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLLI | 13 | 001 | 0000000 | I | SLL | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRLI | 13 | 101 | 0000000 | I | SRL | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRAI | 13 | 101 | 0100000 | I | SRA | RS1 | IMM | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| ADD | 33 | 000 | 0000000 | NONE | ADD | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SUB | 33 | 000 | 0100000 | NONE | SUB | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLL | 33 | 001 | 0000000 | NONE | SLL | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLT | 33 | 010 | 0000000 | NONE | SLT | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SLTU | 33 | 011 | 0000000 | NONE | SLTU | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| XOR | 33 | 100 | 0000000 | NONE | XOR | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRL | 33 | 101 | 0000000 | NONE | SRL | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| SRA | 33 | 101 | 0100000 | NONE | SRA | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| OR | 33 | 110 | 0000000 | NONE | OR | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| AND | 33 | 111 | 0000000 | NONE | AND | RS1 | RS2 | EXEC | SEQ | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| FENCE | 0F | 000 | 兼容保留字段 | NONE | ADD | RS1 | RS2 | EXEC | SEQ | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| ECALL | 73 | 000 | 0x00000073（exact） | NONE | ADD | RS1 | RS2 | EXEC | SEQ | 0 | 0 | 0 | 0 | 1 | 0 | 0 |
| EBREAK | 73 | 000 | 0x00100073（exact） | NONE | ADD | RS1 | RS2 | EXEC | SEQ | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| Illegal | — | — | 不支持的编码 | NONE | ADD | RS1 | RS2 | EXEC | SEQ | 0 | 0 | 0 | 0 | 0 | 0 | 1 |

注：

- I 型普通算术指令的 funct7 位置属于立即数。只有 SLLI、SRLI、SRAI 检查该字段的固定编码。
- BRANCH 的分支条件由 funct3 决定；NEXT_PC_BRANCH 由后续分支比较结果选择 PC+imm 或 PC+4。JAL 的目标由独立 PC+imm 加法器产生，JALR 使用 rs1+imm 后清除 bit 0。
- FENCE 接受 funct3=000，包含正常 FENCE、保留字段及 FENCE.TSO/HINT 编码，在 v0.1 单核有序存储结构中顺序完成。FENCE.I、CSR、RV32M 及其他未支持编码归为 Illegal。
- 对 ECALL/EBREAK 输出独立停止请求，外部执行门控保持 PC 并停止提交。对于 Illegal，同样由外部故障门控抑制状态更新。
