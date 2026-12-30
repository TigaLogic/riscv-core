# Step 00 · 工作树审计（2026-12-29）

检查了全树、唯一的根 AGENTS.md、两类 Git 差异、显式清单、设计图与规格、HDL 声明和编译指令、TB、运行脚本、实验及硬件记录。起点为 refactor/repository-architecture 上的 0888c1dbb5659aab1a58d52eadf3ece225b89b72 加本地工作树。git diff --cached 为空，git diff 显示 1,058 项（含 intent-to-add，975 个重命名、43 新增、37 删除、3 修改）。另有未跟踪的 19 份 migration_evidence 与 165 份流水线文件。AGENTS.md 本地忽略，进度滞后。基线按磁盘实际内容固定，不能从 HEAD 单独复原。排除 .git 与两处 build 的 1,208 个原文件（含一份已忽略的旧 Python 缓存）逐项列于[清单](../../reports/restructuring/files.tsv)。

## 已确认的实现与进度

| Lab | 入口和实际范围 | 原有记录 |
|---|---|---|
| 01 | labs/lab01_single_cycle，rv32im_core → rv32im_system_top，另留 RV32I 路径。异步读、组合 MDU | IMEM 交接 Task 02.1，模块记录到整核和 6.25 MHz 板测。无完整编号计划 |
| 02 | labs/lab02_multi_cycle，rv32im_multicycle_core → rv32im_multicycle_system，FSM、同步 RAM、迭代除法 | Step 01–12、提前执行的 14、A–C、D1、D3 和 50 MHz 板测有记录。索引未列 13。100 MHz 未通过 |
| 03 | labs/lab03_pipeline5 仅双语接入说明。rv32im-pipeline 有 rv32im_pipeline_core、rv32im_pipeline_system、五级握手/前递/阻塞 MDU 和板顶 | docs/architecture/task_plan.md 共 22 行，03.1–20 有设计或验收记录，03.21 JTAG、03.22 基准待做。50 MHz 已有布线记录，100 MHz 未达标 |

Lab 01/02 已使用 rtl/common、rtl/cores/rv32、verification/cores、software/tests、configs、scripts 与 fpga/pynq_z2。生产清单 19/23 项，Lab 03 scripts/rtl.f 共 36 项，引用 Lab 01 branch_unit、next_pc_logic 和 Lab 02 control_pkg（同步存储器、故障与退休类型）。各模块声明无同名冲突。包为 alu_op_pkg、imm_sel_pkg、decode_ctrl_pkg、mdu_op_pkg、core_status_pkg、control_pkg、decode_pkg、execute_pkg、memory_pkg。生产 RTL 无 include。回归分别包含 rv32im_checks.svh 与 pipeline_checks.svh。保留 SYNTHESIS、__ICARUS__、HIGH_WINDOW、VIEW_DATA_IMAGE 与 CHECK。所有 .sv、.svh、.f、TB、脚本与图见逐文件清单。

## 验证和依赖

- Make 原支持前两核 sim/regression/synth/impl。Lab 01 单元、整核与板级自检，Lab 02 复用单元、集成、RV32I、RV32IM 逐提交比较。Lab 03 原入口为 scripts/run_*.sh，单元脚本大多串联双模拟器和独立综合，另有整核、MDU、冒险、随机、波形与失配重放。Icarus 11.0、Vivado 2024.1.1、RISC-V GNU 工具及外部 riscv-tests 87d3bcf7ad7992cf0ba24633bef81f2f5b3de3e2 可见。历史记录有 Icarus 单独展开多周期 system 时的内部断言和沙箱 XSim 限制，须与实际回归区分。
- 有汇编、Python 生成器及参考模型、hex、预期值和测试环境头文件。链接由脚本传参，未发现独立 .ld、CoreMark 源码/移植/许可证或成绩，CoreMark NOT RUN。没有可继承的根 LICENSE 或 CI 配置。
- xc7z020clg400-1，pynq_z2_top、pynq_z2_multicycle_top、pynq_z2_pipeline_top 分别为 6.25、50、50 MHz。H16 125 MHz，D19 BTN0，LED R14/P14/N16/M14，时钟 IP 由 Tcl 生成。流水线复用多周期 XDC 和自检。历史位流在本地 build，未发现 .ltx。USB 设备列表未见目标板，实测 NOT RUN。
- 迁移敏感点包括脚本根路径、Tcl 的 info script、源表相对路径、程序 Python parents[3]、断言搜索目录、波形重放、跨核脚本、ROM 镜像、板级 IP、Markdown 链接与命令。历史日志和生成工程含绝对路径，原样归档。旧 build 包括流水线 34,995 个文件，单独校验。实际运行结果见[基线](../../reports/restructuring/baseline_summary.md)。
