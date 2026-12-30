# Lab 03 仓库审计、复用矩阵与任务计划

开始时 git status --short、暂存与工作区差异均为空。Lab 01 已有 RV32IM 顶层与板测记录。Lab 02 README 记录双模拟器 224 个程序、50 MHz 上板通过，100 MHz System OOC WNS 为 −5.646 ns。这些是历史记录。本轮环境有 Icarus、Vivado 2024.1.1、Vitis riscv64-unknown-elf-gcc。未找到已跟踪的 CoreMark 移植或 .ld 文件。

## 复用矩阵

| 来源 | 处理 | 待验证边界 |
|---|---|---|
| rtl/common 的 alu、immediate_generator、register_file 和编码包 | 直接引用 | RF 无批量初始化，ID 需 WB 旁路 |
| Lab 01 rv32im_instruction_decoder、branch_unit、load_store_unit | 复用组合逻辑 | 加源使用位、M 禁用检查、EX 目标检查和 MEM 请求门控 |
| Lab 02 synchronous_instruction_memory、synchronous_data_memory | 加适配层 | 字索引、同步返回保持、字节使能及冲刷 |
| Lab 02 control_unit、multicycle_lsu | 新建分级控制 | 原接口依赖单指令 FSM |
| Lab 02 multiplier_dsp、divider_iterative | 参考算术和测试向量 | busy 限制连续启动，需弹性乘法流水和可调迭代 |
| Lab 02 verification/reference/rv32im.py、programs、scripts/run_unit_tb.sh | 适配 | 按退休比较、检查真实写沿、加入随机背压 |
| Lab 02 constraints/pynq_z2.xdc、scripts/implement_pynq_z2.tcl | 复用板脚与时钟流程 | 重绑顶层、复位和 50 MHz 约束 |
| Lab 03 新建 | 取指队列、流水寄存器、旁路、冒险、冲刷、退休与计数 | 分模块验收后集成 |

## 任务门槛

每项实现先做自检，再接入调用者。03.1、03.2 为设计，03.3 为独立槽验证。03.4 已完成[取指级独立仿真与综合](../experiments/fetch_stage/verification.md)，已建立 [RV32I 比较基线](../verification/rv32i_baseline.md)。03.5 已完成[译码级独立仿真与综合](../experiments/decode_stage/verification.md)。03.6 已完成[执行级独立仿真与综合](../experiments/execute_stage/verification.md)。03.7 已完成[访存级和同步 RAM 适配器仿真与综合](../experiments/memory_stage/verification.md)。03.8 已完成[写回级仿真与综合](../experiments/writeback_stage/verification.md)。03.9 已完成[流水控制、停止与排空验证](../experiments/pipeline_control/verification.md)。03.10 已完成[双源前递与阻塞保存验证](../experiments/forwarding_unit/verification.md)。03.11 已完成[ID 级 load-use 冒险检测验证](../experiments/hazard_detection/verification.md)。03.12 已完成[跳转、分支与错误路径冲刷验证](../experiments/branch_flush/verification.md)。03.13 已完成[RV32I 整核退休对比](../experiments/rv32im_pipeline_core/verification.md)，综合后 10 ns 时序未满足，50 MHz 独立布线建立余量 +1.893 ns。03.14 已完成[三级弹性乘法器验证](../experiments/multiplier_pipelined/verification.md)。03.15 已完成[恢复除法器 1、2、4 步验证](../experiments/divider_restoring/verification.md)，整核采用每拍 2 步。03.16 已完成[MDU 单次请求与后端排空验证](../experiments/execution_control/verification.md)，50 MHz 独立布线建立余量 +1.399 ns。03.17 已完成[RV32IM 混合依赖回归](../experiments/rv32im_hazard_regression/verification.md)。03.18 已完成[随机差分、断言与 RAM 写事件检查](../experiments/rv32im_random_regression/verification.md)。03.19 已完成[XSim 七类波形与首个失配定位](../experiments/rv32im_waveforms/verification.md)。03.20 已完成[板级 50 MHz 综合与布线](../experiments/pynq_z2_pipeline_top/verification.md)，建立余量 +1.805 ns。03.21 已通过 [PYNQ-Z2 50 MHz 实板自检与 BTN0 重启验证](../experiments/pynq_z2_pipeline_top/hardware_2026-12-29/verification.md)。03.22 已完成[三核 CoreMark RTL 仿真及除法配置对比](../../../../reports/coremark/README.md)。

| Task | 交付与检查 |
|---|---|
| 03.1 | 五级架构、存储器及故障顺序 |
| 03.2 | 四组载荷、握手、取消及旁路时序 |
| 03.3 | 弹性寄存器，检查复位、保持、替换、排空与冲刷 |
| 03.4 | PC、请求跟踪和响应队列，检查连续取指及重定向旧响应 |
| 03.5 | ID，遍历译码、源使用、x0 和 WB 旁路 |
| 03.6 | EX，验证 ALU、目标地址与对齐 |
| 03.7 | LSU 与同步 RAM，检查各宽度及受阻单次请求 |
| 03.8 | WB，逐条核对退休与写回 |
| 03.9 | 局部控制，随机阻塞和排空 |
| 03.10 | 前递优先级及阻塞保存 |
| 03.11 | 检查可变延迟 load-use 和假依赖 |
| 03.12 | 跳转、分支、冲刷与错误路径副作用 |
| 03.13 | RV32I 全指令、冒险、复位、背压和故障回归，通过后开放 M |
| 03.14 | 33 位统一符号、四个 17 位部分积、三级弹性乘法，测 II=1 和 DSP |
| 03.15 | 恢复除法先验 1 步，再测 2/4 步、除零及溢出 |
| 03.16 | mdu 和 execution_control 单次握手与后端排空 |
| 03.17 | RV32IM 混合依赖回归 |
| 03.18 | 随机差分、断言及实际 RAM 写事件 |
| 03.19 | XSim 七类波形与首个失配定位 |
| 03.20 | 20 ns（50 MHz）综合与布线，检查资源、时钟交互、DRC 和前 20 条 setup/hold 路径 |
| 03.21 | 确认板卡与镜像版本后 JTAG 实测 |
| 03.22 | 补齐启动、链接、镜像和 MMIO，比较三核及除法配置。正式 CoreMark 至少 10 秒，验证参数和 CRC，短跑标注 Debug Run。事件可重叠，周期归因互斥 |

## 频率目标与后续优化

先以 50 MHz 完成 03.14–03.22。之后再向 100 MHz 优化，保持五级划分、拍数和接口语义不变，不给重定向加寄存器。沿用 Lab 02 的做法，每次只改一处，先去掉不必要的组合依赖，再以逐拍对照和同一布线流程决定是否采纳。

| 候选 | 对应做法 | 说明 |
|---|---|---|
| 取指请求与重定向解耦 | Lab 02 D3 | 当拍照发请求并标记作废，载荷无条件写入，重定向只控制有效位和指针 |
| 地址窗口只比较高位 | Lab 02 D1 | 适用于两个存储器的范围检查，要求基址按窗口大小对齐 |

两项已在临时副本中通过 03.13 的回归，无阻塞时周期数不变，随机背压下前者会多出少量周期。尚未综合比较，未合入。
