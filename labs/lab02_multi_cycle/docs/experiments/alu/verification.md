# alu — Step 02

Lab 02 通过 [rtl.f](../../../../../configs/multi_cycle/rtl.f) 直接引用 [alu.sv](../../../../../rtl/common/alu/alu.sv) 和 alu_op_pkg。XLEN=32，a、b 和 alu_result 各 32 位。decoded_t.alu_op 和 ctrl_t.alu_op 沿用 4 位操作码。后续控制器按状态覆盖操作选择。相等比较使用 SUB 判零，有符号和无符号比较分别使用 SLT 与 SLTU，避免减法溢出时误判。

[原始自检](../../../../../verification/cores/single_cycle/tb/alu_tb.sv) 每项同时比较 XLEN=32、64、5、1。覆盖 ADD、SUB、AND、OR、XOR、SLL、SRL、SRA、SLT、SLTU，含加减回绕、带符号极值、移位量 0/31/32、算术右移符号填充及非法控制恢复。XSim 与 Icarus 各通过 1534 项。综合使用默认 XLEN=32。

[运行命令与本次综合结果](../reused_units/verification.md)
