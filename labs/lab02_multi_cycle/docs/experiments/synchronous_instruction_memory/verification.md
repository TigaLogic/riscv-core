# synchronous_instruction_memory — Step 04

[ROM](../../../../../rtl/common/memory/synchronous_instruction_memory.sv) · [自检](../../../../../verification/cores/multi_cycle/tb/synchronous_instruction_memory_tb.sv) · [综合与复现记录](../memory/verification.md)

默认 AW=13，容量 8192 × 32 bit。word_addr 是本地字索引，取值 0 到 0x1FFF。取指请求在 S_IF_REQ 的结束沿采样当时的地址。rdata 在该沿的非阻塞赋值生效后更新，IR 在 S_IF_CAPTURE 结束沿采样。连续请求每拍可以返回一个字。en=0 时保持上一次输出。

自检并行驱动默认容量和 AW=2 两个实例，使用不同镜像。10 拍覆盖首尾字、相邻字、0x0FFF 与 0x1000 高地址位切换、禁用期间连续改址和恢复。每次改变输入后先在上升沿前核对旧值，再于上升沿后核对新值。独立观察寄存器检查接收端在同一沿看到前一拍的读数。首个有效读之前不要求输出已知。

综合网表使用满深度测试镜像。逐字核对全部 8192 个输出，可发现高位地址丢失、镜像装载顺序错误或额外延迟。只读取镜像中明确定义的位置。
