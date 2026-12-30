# register_file — Step 02

Lab 02 通过 [rtl.f](../../../../../configs/multi_cycle/rtl.f) 直接引用 [register_file.sv](../../../../../rtl/common/register_file/register_file.sv)。保留两个组合读口 rs1/rs2 和单上升沿写口 rd、wb_data、reg_write。x0 读零，写入无效。x1–x31 没有整组复位，使用前需初始化。后续数据通路在 ID 锁存 rs1_data、rs2_data，实际写使能由复位、故障、写回状态和 rd 非零共同限定。

[原始自检](../../../../../verification/cores/single_cycle/tb/register_file_tb.sv) 先检查未写入时的 x0，再通过写口初始化所有普通寄存器。覆盖 1024 对有序读地址、禁止写、同址双读、连续改写、下降沿和写入前后可见性。每项同时核对两个端口。XSim 与 Icarus 各通过 1114 项。

[运行命令与本次综合结果](../reused_units/verification.md)
