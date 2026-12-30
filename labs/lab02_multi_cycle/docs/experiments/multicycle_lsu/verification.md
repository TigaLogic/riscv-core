# multicycle_lsu — Step 03

[RTL](../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_lsu.sv) · [译码与 LSU 联合自检](../../../../../verification/cores/multi_cycle/tb/multicycle_lsu_tb.sv) · [运行命令和综合结果](../decode_lsu/verification.md)

## 多周期接线

组合模块复用 Lab 01 load_store_unit。输入 decoded 来自当前 IR，b 是 ID 锁存的第二操作数，mdr 保存未扩展的原始读字。地址以字节计，保持全部 32 位。模块不生成总线使能。

| 状态 | 使用的数据 | 输出条件 |
|---|---|---|
| S_EX_MEM | 当前 alu_result | 先判断 data_misalign。对齐反馈独立于 write_allowed，避免与故障门控形成组合环 |
| S_MEM_RD_REQ / S_MEM_RD_CAPTURE | aluout | 保存原字的捕获沿由外部控制，写掩码和读提交掩码为零 |
| S_MEM_WR | aluout、b | 仅合法、对齐的 Store 且 write_allowed 时输出 dmem_wstrb 和通道对齐的 dmem_wdata |
| S_WB_LOAD | aluout、mdr | 合法对齐 Load 输出 load_result 与 load_mask。提交时另记录原始 mdr |
| 其余状态 | 地址端维持 aluout | 写掩码、写数据、读掩码和提取值为零 |

写许可须由外层同时检查复位、当前及锁存故障、地址范围和写请求。data_misalign 仅在相应访存检查阶段使用。load_mask 对接 retire_mem_rmask，随提交有效信号采样。非法 funct3 在译码阶段拒绝。对齐错误与访问越界由不同信号表示。

## 检查范围

测试平台以真实译码器驱动 LSU，按字节构造独立期望值。2 种方向 × 8 种 funct3 × 4 个偏移 × 2 个互补数据字 × 7 次采样，另有 2 项非访存检查，共 898 项。每次同时核对地址、对齐、两组掩码和读写数据。

- 字节覆盖全部通道。半字验证低、高两组与奇地址。字只允许偏移 0。
- 互补原字 80FF7F00 和 7F0080FF 让每个字节及两个半字均覆盖正负符号位。对比 LB/LBU、LH/LHU，LW 保留原字。
- 将当前地址和保存地址设置为互补值，随后交换，检查阶段选择。写许可关闭、错位、错误阶段、非法指令、故障状态均检查零写掩码。
- 本步直接激励阶段输入。同步 RAM 读延迟、总线请求、越界故障和实际寄存器写回由后续集成验证。
