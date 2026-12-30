[English](README.md) | [简体中文](README.zh-CN.md)

# Phase 2 · RISC-V Core Development

本项目以 RV32IM 为起点，面向可配置、可复用的嵌入式 RV32 处理器 IP。各核独立控制时序，通过显式接口共享 [公共 RTL](rtl/common/)。目前验证范围是 RV32I 和 M 扩展的既有实现，指令覆盖、异常与存储限制见各 Lab 记录。

## Phase 2 路线与当前状态

Lab 是按顺序推进的学习和验收里程碑。一个 CPU 版本可经历多个 Lab。前三个核保留各自的数据通路和周期行为。Production Core 作为长期工程 IP 独立演进，Lab11 只承担该阶段的集成验收。完成 Lab08 后启动 Phase 3 与魔塔 SoC 集成，同时继续按顺序完成 Lab09–11。

| Lab | 目标 | 状态 |
|---|---|---|
| 01 | [单周期 single_cycle](labs/lab01_single_cycle/README.zh-CN.md) | 组合 MDU、异步读。已有 6.25 MHz 板测 |
| 02 | [多周期 multi_cycle](labs/lab02_multi_cycle/README.zh-CN.md) | FSM、同步 BRAM。已有 50 MHz 板测，100 MHz 未通过 |
| 03 | [五级流水线 pipeline5](labs/lab03_five_stage_pipeline/README.zh-CN.md) | IF/ID/EX/MEM/WB、阻塞 MDU。03.21 通过 50 MHz 实板自检和 BTN0 重启验证。03.22 CoreMark RTL 仿真通过 |
| 04 | CSR、陷阱与中断 | 计划 |
| 05 | PMP 与特权模式 | 计划 |
| 06 | ISA 扩展 | 计划 |
| 07 | 正式引入 Cache | 计划 |
| 08 | 正式引入 AXI 接口 | 计划 |
| 09 | 分支预测 | 计划 |
| 10 | 非阻塞执行 | 计划 |
| 11 | 调试、RTOS 与核集成 | 计划 |

## 工程组织与验证

[仓库架构](docs/architecture/repository_architecture.md)说明公共 IP、核与实验的边界。核的 SystemVerilog 源表在 configs 下，按包、模块、系统的顺序独立编译。rtl/common 存放复用模块，rtl/cores/rv32 存放各核。verification/cores 存放测试平台、断言和参考模型，software/tests 存放程序、镜像与生成器。labs 保留各阶段的双语手册、规范、图和实验记录。

| 核 | 编译顺序 | 顶层与时钟 | 既有验证范围 |
|---|---|---|---|
| single_cycle | [19 项](configs/single_cycle/rtl.f) | [配置](configs/single_cycle/core.sh) | 40 个 RV32I 助记符和 8 条 M 指令 |
| multi_cycle | [23 项](configs/multi_cycle/rtl.f) | [配置](configs/multi_cycle/core.sh) | 38 条 RV32I 与 8 条 M 正常提交，ECALL/EBREAK 停机 |
| pipeline5 | [36 项](configs/pipeline5/rtl.f) | [配置](configs/pipeline5/core.sh) | 同步存储器，整核默认 ENABLE_M=0，RV32IM 回归和板顶启用 M |

从仓库根运行。需要 Bash、GNU Make、Python 3.9+、Icarus 11、RISC-V GNU Binutils。XSim、综合和实现需要 Vivado 2024.1 系列，流水线绘图还需 matplotlib。test 与 sim 执行整核冒烟。前两核默认 Icarus，可选 SIM=xsim。流水线沿用双模拟器比较，完整回归还包括单元综合、冒险、随机、波形和板级行为测试。无 CORE 的 regression 顺序运行三核。Lab02 和 Lab03 可用 SUITE 追加 46 个外部程序。输出位于 build 下。

`make coremark` 在三核 RTL 上运行两组种子，包括流水线 DIV_STEPS=1/2/4。需要 Verilator 5、主机 GCC/G++ 和 RISC-V GCC 工具链。未指定 COREMARK_DIR 时首次运行获取固定版本的 EEMBC 源码。`make coremark MODE=debug` 可短跑自检，不计分。按 6.25/50/50 MHz 模拟时钟折算，三核性能组分别为 20.18/29.31/83.87 次迭代每秒。[环境、适用范围与日志](reports/coremark/README.md)

```bash
make help
make test CORE=single_cycle
source /path/to/Vivado/2024.1/settings64.sh
make sim CORE=multi_cycle SIM=xsim
make test CORE=pipeline5
make regression CORE=multi_cycle SUITE=/path/to/riscv-tests
make regression
make synth CORE=single_cycle
make impl CORE=pipeline5
```

## FPGA 与 PYNQ-Z2 验证

[板级工程](fpga/pynq_z2/)使用 xc7z020clg400-1 与 125 MHz 输入。synth 生成独立综合报告，流水线还做 20 ns 独立布线。impl 使用对应 XDC、Clocking Wizard 与自检 ROM，检查时序和 DRC 后在 build/pynq_z2 下生成位流，不会烧录。检查 implementation_result.txt 和位流哈希，多周期和流水线还要检查路由网表仿真。确认板卡、镜像和时钟后再单独通过 JTAG 验证 LED 签名和 BTN0 重启。

[Lab01 板测](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md)和 [Lab02 板测](labs/lab02_multi_cycle/docs/experiments/pynq_z2_multicycle_top/verification.md)来自历史验收。[Lab03 板级实现](labs/lab03_five_stage_pipeline/docs/experiments/pynq_z2_pipeline_top/verification.md)满足 50 MHz。[03.21 实板记录](labs/lab03_five_stage_pipeline/docs/experiments/pynq_z2_pipeline_top/hardware_2026-12-29/verification.md)包含 JTAG 配置状态和用户确认的自检及 BTN0 重启结果。独立系统 100 MHz 未收敛。Icarus 11 单独展开多周期和流水线系统顶层存在内部断言，使用原有 TB 或 XSim。见[本轮回归](reports/restructuring/regression_comparison.md)、[迁移映射](docs/maintenance/migration_map.md)与[早期双核记录](docs/verification/repository_refactoring.md)。

复现 Lab02 全部 224 个程序使用上面的 SUITE 命令。两核的首次迁移记录中，Lab02 共提交 127,504 条指令，迁移前后轨迹一致。Lab01 和 Lab02 板级建立余量分别为 +14.480 ns 和 +0.876 ns。当前三核均使用独立的指令和数据存储器。CSR、中断、特权模式、压缩指令和缓存尚未集成。

## Lab 01 实现与历史证据

- [系统架构 v0.1](labs/lab01_single_cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [单周期数据通路 v0.2](labs/lab01_single_cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.png)
- [指令存储器（IMEM）设计规范](labs/lab01_single_cycle/docs/specifications/instruction_memory.md)
- [指令存储器（IMEM）验证记录](labs/lab01_single_cycle/docs/experiments/instruction_memory/verification.md)
- [程序计数器（PC）设计规范](labs/lab01_single_cycle/docs/specifications/program_counter.md)
- [程序计数器（PC）验证记录](labs/lab01_single_cycle/docs/experiments/program_counter/verification.md)
- [取指架构](labs/lab01_single_cycle/docs/architecture/instruction_fetch.md)
- [取指集成设计规范](labs/lab01_single_cycle/docs/specifications/instruction_fetch.md)
- [取指集成验证记录](labs/lab01_single_cycle/docs/experiments/instruction_fetch/verification.md)
- [寄存器堆（RF）设计规范](labs/lab01_single_cycle/docs/specifications/register_file.md)
- [寄存器堆（RF）验证记录](labs/lab01_single_cycle/docs/experiments/register_file/verification.md)
- [立即数生成器（ImmGen）设计规范](labs/lab01_single_cycle/docs/specifications/immediate_generator.md)
- [立即数生成器（ImmGen）验证记录](labs/lab01_single_cycle/docs/experiments/immediate_generator/verification.md)
- [算术逻辑单元（ALU）设计规范](labs/lab01_single_cycle/docs/specifications/alu.md)
- [算术逻辑单元（ALU）验证记录](labs/lab01_single_cycle/docs/experiments/alu/verification.md)
- [指令译码与控制单元设计规范](labs/lab01_single_cycle/docs/specifications/instruction_decoder.md)
- [指令译码控制信号表](labs/lab01_single_cycle/docs/specifications/instruction_decoder_control_table.md)
- [指令译码验证记录](labs/lab01_single_cycle/docs/experiments/instruction_decoder/verification.md)
- [分支比较单元设计规范](labs/lab01_single_cycle/docs/specifications/branch_unit.md)
- [分支比较单元验证记录](labs/lab01_single_cycle/docs/experiments/branch_unit/verification.md)
- [下一 PC 控制设计规范](labs/lab01_single_cycle/docs/specifications/next_pc_logic.md)
- [下一 PC 控制验证记录](labs/lab01_single_cycle/docs/experiments/next_pc_logic/verification.md)
- [数据存储器（DMEM）设计规范](labs/lab01_single_cycle/docs/specifications/data_memory.md)
- [数据存储器（DMEM）验证记录](labs/lab01_single_cycle/docs/experiments/data_memory/verification.md)
- [访存单元（LSU）设计规范](labs/lab01_single_cycle/docs/specifications/load_store_unit.md)
- [访存单元（LSU）验证记录](labs/lab01_single_cycle/docs/experiments/load_store_unit/verification.md)
- [RV32I Core 实际集成架构](labs/lab01_single_cycle/docs/architecture/rv32i_core_integration.md)
- [RV32I Core 集成设计规范](labs/lab01_single_cycle/docs/specifications/rv32i_core.md)
- [RV32I Core 集成验证记录](labs/lab01_single_cycle/docs/experiments/rv32i_core/verification.md)
- [乘除法单元（MDU）设计规范](labs/lab01_single_cycle/docs/specifications/mdu.md)
- [乘除法单元（MDU）验证记录](labs/lab01_single_cycle/docs/experiments/mdu/verification.md)
- [RV32IM Core 实际集成架构](labs/lab01_single_cycle/docs/architecture/rv32im_core_integration.md)
- [RV32IM Core 集成设计规范](labs/lab01_single_cycle/docs/specifications/rv32im_core.md)
- [RV32IM Core 集成验证记录](labs/lab01_single_cycle/docs/experiments/rv32im_core/verification.md)
- [PYNQ-Z2 FPGA 实际架构](labs/lab01_single_cycle/docs/architecture/pynq_z2_implementation.md)
- [PYNQ-Z2 顶层规范](labs/lab01_single_cycle/docs/specifications/pynq_z2_top.md)
- [RV32IM 最终控制信号表](labs/lab01_single_cycle/docs/specifications/rv32im_instruction_decoder_control_table.md)
- [系统验证与 FPGA 实现记录](labs/lab01_single_cycle/docs/experiments/pynq_z2/verification.md)
- [PYNQ-Z2 上板操作说明](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_programming.md)
- [Lab 01 实际上板验证记录](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md)

指令存储器（IMEM）在两种仿真器上分别通过 40 项行为自检，Icarus 额外正确拒绝三种非法参数配置。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，IMEM 测试镜像使用 22 个逻辑 LUT、0 个 FF、0 个 BRAM。整核时序见下方 RV32IM 集成结果。

程序计数器（PC）在两种仿真器上分别通过两种复位向量配置下的 33 项自检。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，默认复位向量配置使用 32 个 FDRE 触发器、0 个 LUT、0 个 BRAM。

取指集成在两种仿真器上分别通过 314 项自检，覆盖全部 256 字指令存储器顺序取指及访问故障恢复。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，默认参数与测试镜像使用 19 个逻辑 LUT、31 个 FF、8 个 CARRY4、0 个 BRAM。

寄存器堆（RF）在两种仿真器上分别通过 1114 项自检，覆盖全部 1024 组双读地址组合。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 113 个 Slice LUT（65 个逻辑 LUT、48 个分布式 RAM LUT）、0 个 FF、0 个 BRAM。

立即数生成器（ImmGen）在两种仿真器上分别通过 205 项自检，覆盖 I/S/B/U/J 格式、共享立即数选择编码及未定义选择。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 32 个逻辑 LUT、0 个 FF、0 个 BRAM。

算术逻辑单元（ALU）在两种仿真器上分别通过四种 XLEN 配置下的 1534 项自检，包括 1280 组确定种子的随机操作数。Vivado 2024.1.1 面向 xc7z020clg400-1 的默认 32 位 ALU 独立综合通过，使用 420 个逻辑 LUT、24 个 CARRY4、0 个 FF、0 个 DSP、0 个 BRAM。

指令译码与控制单元在两种仿真器上分别通过 2318 项自检，覆盖全部 40 条 RV32I 基础指令及 1473 项非法或未支持编码。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 56 个逻辑 LUT、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。

分支比较单元在两种仿真器上分别通过 1040 项自检，覆盖六种分支条件及两种译码使能值。下一 PC 控制在两种仿真器上分别通过 45 项自检，其中 22 项连接实际 Decoder、ImmGen、ALU 及分支比较单元。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，分支比较单元使用 72 个逻辑 LUT 和 18 个 CARRY4，下一 PC 控制使用 65 个逻辑 LUT 和 8 个 CARRY4。两者均使用 0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。

数据存储器（DMEM）在两种仿真器上分别通过四种配置下的 2753 项行为自检，Icarus 额外正确拒绝四种非法参数配置。Vivado 2024.1.1 面向 xc7z020clg400-1 的默认 1 KiB DMEM 独立综合通过，使用 179 个 Slice LUT（51 个逻辑 LUT、128 个分布式 RAM LUT）、0 个 FF、0 个 Latch、0 个 BRAM。

访存单元（LSU）在两种仿真器上分别通过 950 项自检，包括 774 项直接检查，以及连接实际 Decoder、ImmGen、ALU、LSU 和 DMEM 的 176 项集成检查。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 96 个逻辑 LUT、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。

集成 RV32I 系统在两种仿真器上分别通过 20 个程序、停止及故障场景下的 232 项自检，覆盖全部 40 条 RV32I 基础指令。此前模块 22 次回归全部通过。Vivado 2024.1.1 面向 xc7z020clg400-1 的实际填充指令镜像系统独立综合使用 1342 个 Slice LUT（1166 个逻辑 LUT、176 个分布式 RAM LUT）、139 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM，组合环路为零。初次 10 ns 分析参考周期 WNS 为 -9.631 ns。采用 20 ns（50 MHz）时钟约束重新综合后满足已指定的综合后时序约束（WNS +0.369 ns，WHS +0.283 ns），资源用量一致。布局布线及时序和板级验证仍待执行。

乘除法单元（MDU）在两种仿真器上分别通过 6181 项自检，覆盖全部八种 RV32M 运算、边界操作数及各运算的 512 组确定种子随机操作数。Vivado 2024.1.1 面向 xc7z020clg400-1 独立综合通过，使用 1468 个逻辑 LUT、189 个 CARRY4、4 个 DSP48E1、0 个 FF、0 个 Latch。四种乘法均满足原 20 ns 组合路径预算，除法及取余未满足，综合后最大路径估计为 108.088 ns。采用 125 ns（8 MHz）参考预算重新综合后全部已指定路径约束通过（WNS +16.912 ns、TNS 0）。

RV32IM 整核集成在两种仿真器上分别通过 2329 项扩展译码检查和 271 项系统检查，覆盖全部 48 条 RV32I/M 指令及 19 条 M 指令动态提交；原有 26 次独立模块和 RV32I 回归运行全部通过。Vivado 2024.1.1 面向 xc7z020clg400-1 在相同 125 ns（8 MHz）约束及指令镜像下分别综合 RV32I 和 RV32IM。RV32IM 使用 2896 个 Slice LUT（其中 176 个分布式 RAM LUT）、140 个 FF、253 个 CARRY4、4 个 DSP48E1、0 个 Latch 和 0 个 BRAM。综合后 WNS +12.339 ns，关键路径估计 112.349 ns，零组合环路。PYNQ-Z2 布局布线及 Bitstream 生成结果见下方系统验证与 FPGA 实现。

PYNQ-Z2 系统验证与 FPGA 实现使用 Vivado 2024.1.1 完成。全部 30 次回归通过，两种仿真器分别通过 19359 项自检；板级自检验证完整 Trace、复位、故障及 PASS/FAIL 签名。初始 10 MHz 完全布线后的 WNS 为 -12.234 ns，采用 6.25 MHz（160 ns）降低时钟频率并改进复位同步后，最终 WNS +14.480 ns、WHS +0.122 ns，TNS/THS 均为零，内部未约束端点及 DRC 错误为零。最终使用 2760 个 Slice LUT、97 个 FF、4 个 DSP48E1、0 个 BRAM 和 1 个 MMCM，Bitstream 已生成。2026-12-20 完成 USB-JTAG 下载和配置回读验证，用户确认 LD1、LD3 点亮及 BTN0 复位恢复，Lab 01 上板验证通过。官方架构测试套件尚未执行。

[指令存储器原始交接文档](docs/handoffs/instruction_memory_handoff.md)
