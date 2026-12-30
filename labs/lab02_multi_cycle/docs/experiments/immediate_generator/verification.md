# immediate_generator — Step 02

Lab 02 通过 [rtl.f](../../../../../configs/multi_cycle/rtl.f) 直接引用 [immediate_generator.sv](../../../../../rtl/common/immediate/immediate_generator.sv) 和 imm_sel_pkg。32 位 instr 来自 IR，decoded_t.imm_sel 的三位编码直接选择格式，32 位组合输出 imm 供共享 ALU 使用。B/J 输出已补齐 bit 0，后续计算目标时无需再左移。

[原始自检](../../../../../verification/cores/single_cycle/tb/immediate_generator_tb.sv) 覆盖 I/S 的 −2048 至 2047 边界、B 的 −4096 和 4094、J 的 −1048576 和 1048574、U 的高位及低 12 位补零。另检查分散字段、相同指令切换格式、NONE、保留及未知选择和恢复。XSim 与 Icarus 各通过 205 项。

[运行命令与本次综合结果](../reused_units/verification.md)
