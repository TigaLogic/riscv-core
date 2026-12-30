# multicycle_decoder — Step 03

[RTL](../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_decoder.sv) · [独立参考表与自检](../../../../../verification/cores/multi_cycle/tb/multicycle_decoder_tb.sv) · [运行命令和综合结果](../decode_lsu/verification.md)

## 译码契约

输入 instr 来自 IR，输出 decoded_t 的 rs1、rs2、rd 和 funct3 始终保留指令原始位。复用 Lab 01 的 instruction_decoder 和 rv32im_instruction_decoder 校验编码，转换为多周期指令类。ENABLE_M 默认 0。仅 CLASS_MDU 的 mdu_op 表示运算，数值等于 funct3；仅依赖 mdu_op 非零会漏掉 MUL。legal 表示编码受支持，ECALL、EBREAK 合法但停止且不提交。写使能、访存请求与 MDU 启动由后续控制器按状态产生。

| opcode (hex) | 接受条件 | 类及运算 | 立即数 |
|---|---|---|---|
| 33 | funct7=00，funct3 顺序 0–7 | ALU，ADD/SLL/SLT/SLTU/XOR/SRL/OR/AND | NONE |
| 33 | funct7=20，仅 funct3=0/5 | ALU，SUB/SRA | NONE |
| 33 | funct7=01 且 ENABLE_M=1 | MDU，MUL/MULH/MULHSU/MULHU/DIV/DIVU/REM/REMU | NONE |
| 13 | funct3=0/2/3/4/6/7，立即数高位任意 | ALU，ADDI/SLTI/SLTIU/XORI/ORI/ANDI | I |
| 13 | funct3=1 仅高七位 00；funct3=5 仅 00/20 | ALU，SLLI/SRLI/SRAI | I |
| 03 | funct3=0/1/2/4/5 | LOAD，LB/LH/LW/LBU/LHU | I |
| 23 | funct3=0/1/2 | STORE，SB/SH/SW | S |
| 63 | funct3=0/1、4/5、6/7 | BRANCH，分别用 SUB 判零、SLT、SLTU。每对后者反相 | B |
| 6F / 67 | JAL 任意，JALR 仅 funct3=0 | JAL / JALR | J / I |
| 37 / 17 | 任意 | LUI / AUIPC | U |
| 0F | funct3=0，忽略保留字段 | FENCE | NONE |
| 73 | 仅 00000073 / 00100073 | ECALL / EBREAK | NONE |

表内 funct7 值用十六进制表示。其他编码进入 CLASS_ILLEGAL 且 legal=0，包括关闭 M 时的全部 M 编码、FENCE.I、CSR、错误的移位高位和非法 JALR。非运算类默认 ADD。分支目标计算阶段由控制器选 ADD，比较阶段再使用译码结果。

## 检查范围

同一个指令字同时驱动 RV32I 默认配置与 ENABLE_M=1 配置。独立参考函数逐字段构造预期值，按完整 packed 值做四态比较。遍历 128 × 8 × 128 组 opcode、funct3、funct7，固定不同的非零寄存器索引。另扫 4096 个寄存器字段全零的 SYSTEM 立即数，补 NOP、FENCE、FENCE.I、JALR x0。共 135172 个向量，主矩阵中恰有八个 M 编码改变合法性。该扫描覆盖编码维度，未穷举所有 32 位指令字。
