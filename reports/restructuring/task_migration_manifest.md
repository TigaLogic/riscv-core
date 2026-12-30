# Task 迁移清单

| 记录 | 原路径 | 现路径与范围 |
|---|---|---|
| Lab01 | docs/handoffs/instruction_memory_handoff.md 和 labs/lab01_single_cycle | [Task 02.1](../../docs/handoffs/instruction_memory_handoff.md) 交接及[手册](../../labs/lab01_single_cycle/README.zh-CN.md)原位保留。02.2 为交接中的后续引用。无统一任务总表，未给模块另编号码 |
| Lab02 | labs/lab02_multi_cycle/docs/experiments/index.md | [原索引](../../labs/lab02_multi_cycle/docs/experiments/index.md)未动，13 个编号步骤（01–12、提前执行的 14）。A–C、D1、D3、板级和候选项状态保留。未补 Step 13 |
| Lab03 | rv32im-pipeline/docs/architecture/task_plan.md | [labs/lab03_five_stage_pipeline/docs/architecture/task_plan.md](../../labs/lab03_five_stage_pipeline/docs/architecture/task_plan.md)，22 → 22 |
| 接入说明 | labs/lab03_pipeline5/README* | [双语历史说明](../../labs/lab03_five_stage_pipeline/docs/import/README.zh-CN.md)，2 → 2 |

Lab01 的 360 份文件与 Lab02 的 415 份文件保持原路径及内容。Lab03 原计划整份逐字节相同，包含标题、交付要求、状态、历史复用矩阵和优化候选。矩阵内 Lab02 旧路径对应现有[模型](../../verification/cores/multi_cycle/reference/rv32im.py)、[程序](../../software/tests/multi_cycle/)、[单元入口](../../scripts/simulation/multi_cycle/run_unit_tb.sh)、[XDC](../../fpga/pynq_z2/constraints/multi_cycle/pynq_z2.xdc)和[实现 Tcl](../../fpga/pynq_z2/scripts/multi_cycle/implement_pynq_z2.tcl)。实际 RTL 路径见[流水线源表](../../configs/pipeline5/rtl.f)和[逐文件映射](files.tsv)。

原计划两侧 SHA-256 均为 ff45348348d555e01a692ed1431b16d6cf03591bcda7a5fc5ad0abe3d158f86e

| Task | 原交付与检查 | 保留状态 |
|---|---|---|
| 03.1 | 五级架构、存储器及故障顺序 | 设计完成 |
| 03.2 | 四组载荷、握手、取消及旁路时序 | 设计完成 |
| 03.3 | 弹性寄存器，检查复位、保持、替换、排空与冲刷 | 已完成 |
| 03.4 | PC、请求跟踪和响应队列，检查连续取指及重定向旧响应 | 已完成 |
| 03.5 | ID，遍历译码、源使用、x0 和 WB 旁路 | 已完成 |
| 03.6 | EX，验证 ALU、目标地址与对齐 | 已完成 |
| 03.7 | LSU 与同步 RAM，检查各宽度及受阻单次请求 | 已完成 |
| 03.8 | WB，逐条核对退休与写回 | 已完成 |
| 03.9 | 局部控制，随机阻塞和排空 | 已完成 |
| 03.10 | 前递优先级及阻塞保存 | 已完成 |
| 03.11 | 检查可变延迟 load-use 和假依赖 | 已完成 |
| 03.12 | 跳转、分支、冲刷与错误路径副作用 | 已完成 |
| 03.13 | RV32I 全指令、冒险、复位、背压和故障回归，通过后开放 M | 已完成 |
| 03.14 | 33 位统一符号、四个 17 位部分积、三级弹性乘法，测 II=1 和 DSP | 已完成 |
| 03.15 | 恢复除法先验 1 步，再测 2/4 步、除零及溢出 | 已完成 |
| 03.16 | mdu 和 execution_control 单次握手与后端排空 | 已完成 |
| 03.17 | RV32IM 混合依赖回归 | 已完成 |
| 03.18 | 随机差分、断言及实际 RAM 写事件 | 已完成 |
| 03.19 | XSim 七类波形与首个失配定位 | 已完成 |
| 03.20 | 20 ns（50 MHz）综合与布线，检查资源、时钟交互、DRC 和前 20 条 setup/hold 路径 | 已完成 |
| 03.21 | 确认板卡与镜像版本后 JTAG 实测 | 待执行 |
| 03.22 | 补齐启动、链接、镜像和 MMIO，比较三核及除法配置。正式 CoreMark 至少 10 秒，验证参数和 CRC，短跑标注 Debug Run。事件可重叠，周期归因互斥 | 待执行 |
