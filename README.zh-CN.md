[English](README.md) | [简体中文](README.zh-CN.md)

# Phase 2 · RISC-V Core Development

本项目以 RV32IM 为起点，面向可配置、可复用的嵌入式 RV32 处理器 IP。各核独立控制时序，通过显式接口共享 [公共 RTL](rtl/common/)。目前验证范围是 RV32I 和 M 扩展的既有实现，指令覆盖、异常与存储限制见各 Lab 记录。

## 六个里程碑与 Lab 路线

| 里程碑 | Lab 与目标 | 整核状态 |
|---|---|---|
| [single_cycle](labs/lab01_single_cycle/README.zh-CN.md) | 01 单周期 | IMPLEMENTED · SIMULATED · SYNTHESIZED · TIMING VERIFIED · HARDWARE VERIFIED (6.25 MHz) |
| [multi_cycle](labs/lab02_multi_cycle/README.zh-CN.md) | 02 多周期 | IMPLEMENTED · SIMULATED · SYNTHESIZED · TIMING VERIFIED · HARDWARE VERIFIED (50 MHz)，100 MHz 未收敛 |
| [pipeline5](labs/lab03_pipeline5/README.zh-CN.md) | 03 五级阻塞流水线 | DESIGNED，待正式接入 |
| embedded | 04 CSR、陷阱与中断 → 05 特权与 PMP → 06 ISA 扩展与取指优化 → 07 缓存和存储子系统 → 08 总线和内存顺序 | PLANNED |
| high_performance | 09 分支预测 → 10 非阻塞执行 | PLANNED |
| production | 11 调试、RTOS 与核验收 | PLANNED，内部工程目标 |

## 目录与构建

[工程架构](docs/development/repository_architecture.md) 说明源码、配置和依赖。核位于 `rtl/cores/rv32/`，验证位于 `verification/cores/`，程序位于 `software/tests/`，板级工程位于 `fpga/pynq_z2/`。从仓库根执行，CORE 可取 single_cycle 或 multi_cycle。需要 Bash、GNU Make、Python 3.9+、Icarus 11、RISC-V GNU Binutils 和 Vivado 2024.1 系列。

```bash
make sim CORE=single_cycle
make regression CORE=multi_cycle
source /path/to/Vivado/2024.1/settings64.sh
make sim CORE=multi_cycle SIM=xsim
make synth CORE=single_cycle
make impl CORE=multi_cycle
```

PYNQ-Z2 使用 xc7z020clg400-1。默认仿真使用 Icarus。综合为独立设计分析，板级实现生成位流。每次构建使用独立的 `build/` 子目录。[迁移回归记录](docs/verification/repository_refactoring.md) 区分本次运行与历史板测。Lab 02 历史 224 个程序中，默认运行 178 个，其余 46 个需要 `SUITE=/path/to/riscv-tests`。CoreMark 尚无分数，BENCHMARK VERIFIED 待测。未来核及 CoreMark 入口返回非零。

复现 224 个程序可执行下列命令。板测记录见 [Lab 01](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md) 与 [Lab 02](labs/lab02_multi_cycle/docs/experiments/pynq_z2_multicycle_top/verification.md)。指令约束、模块接口和工具细节见[单周期手册](labs/lab01_single_cycle/README.zh-CN.md)和[多周期手册](labs/lab02_multi_cycle/README.zh-CN.md)。

```bash
make regression CORE=multi_cycle SUITE=/path/to/riscv-tests
```

两个核均已重新通过 Icarus 回归、XSim 整核测试、综合与板级实现。Lab 02 的 224 个程序共 127,504 次提交，迁移前后轨迹一致。重新布线的建立余量分别为 +14.480 ns 和 +0.876 ns。HARDWARE VERIFIED 引用历史上板自检。

## 源码与配置

| 入口 | 单周期 | 多周期 |
|---|---|---|
| 编译顺序 | [19 个源文件](configs/single_cycle/rtl.f) | [23 个源文件](configs/multi_cycle/rtl.f) |
| 顶层、回归与时钟 | [single_cycle](configs/single_cycle/core.sh) | [multi_cycle](configs/multi_cycle/core.sh) |
| 支持范围 | 40 条 RV32I 指令助记符及 8 条 M 扩展指令 | 38 条 RV32I 指令和 8 条 M 扩展指令正常提交，ECALL 和 EBREAK 停机 |

两个核均使用独立指令和数据存储器。CSR、中断、特权模式、压缩指令和缓存属于后续实验。编译清单以仓库根目录为基准。板级时钟、复位和引脚约束集中在 [PYNQ-Z2](fpga/pynq_z2/)。回归产物与位流分别写入 `build/<core>/` 和 `build/pynq_z2/<core>/`。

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
