[English](README.md) | [简体中文](README.zh-CN.md)

# RISC-V Core

目标 FPGA 为 PYNQ-Z2（XC7Z020）。各微架构独立实现，共用 [common/rtl](common/rtl/) 中的寄存器堆、ALU、立即数生成器及配套编码包。

## 微架构路线

| 微架构 | 状态 |
|---|---|
| [RV32IM 单周期](rv32im-single-cycle/README.zh-CN.md) | 当前开发，指令存储器（IMEM）、程序计数器（PC）、取指集成、寄存器堆（RF）、立即数生成器（ImmGen）、算术逻辑单元（ALU）、指令译码与控制单元、分支比较单元、下一 PC 控制、数据存储器（DMEM）及访存单元（LSU）行为验证及综合通过，RV32I 整核集成、功能验证及系统综合完成，独立乘除法单元（MDU）和 RV32IM 整核集成、功能验证及系统综合完成，PYNQ-Z2 FPGA 实现、Bitstream 生成及上板验证完成 |
| [RV32IM 多周期](rv32im-multi-cycle/README.zh-CN.md) | Step 12 RV32IM 整核逐提交差分通过。两种仿真器各运行 224 个程序，随机提交 114,783 条。[50 / 100 MHz 布线检查](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/step14_baseline/verification.md)均未通过建立检查。 [A–C 基线与方案](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/timing_abc/verification.md)。经 [D1](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/dmem_window_check/verification.md) 和 [D3](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/fault_capture/verification.md) 优化后，System 在 50 MHz 独立布线中通过完整时序，100 MHz 未通过。[PYNQ-Z2 50 MHz 板级实现](rv32im-multi-cycle/docs/experiments/pynq_z2_multicycle_top/verification.md)通过时序并生成 Bitstream，尚未上板。 |
| RV32IM 流水线 | 规划中 |
| RV64IM 流水线 | 规划中 |

## 当前实现

- [系统架构 v0.1](rv32im-single-cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [单周期数据通路 v0.2](rv32im-single-cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.png)
- [指令存储器（IMEM）设计规范](rv32im-single-cycle/docs/specifications/instruction_memory.md)
- [指令存储器（IMEM）验证记录](rv32im-single-cycle/docs/experiments/instruction_memory/verification.md)
- [程序计数器（PC）设计规范](rv32im-single-cycle/docs/specifications/program_counter.md)
- [程序计数器（PC）验证记录](rv32im-single-cycle/docs/experiments/program_counter/verification.md)
- [取指架构](rv32im-single-cycle/docs/architecture/instruction_fetch.md)
- [取指集成设计规范](rv32im-single-cycle/docs/specifications/instruction_fetch.md)
- [取指集成验证记录](rv32im-single-cycle/docs/experiments/instruction_fetch/verification.md)
- [寄存器堆（RF）设计规范](rv32im-single-cycle/docs/specifications/register_file.md)
- [寄存器堆（RF）验证记录](rv32im-single-cycle/docs/experiments/register_file/verification.md)
- [立即数生成器（ImmGen）设计规范](rv32im-single-cycle/docs/specifications/immediate_generator.md)
- [立即数生成器（ImmGen）验证记录](rv32im-single-cycle/docs/experiments/immediate_generator/verification.md)
- [算术逻辑单元（ALU）设计规范](rv32im-single-cycle/docs/specifications/alu.md)
- [算术逻辑单元（ALU）验证记录](rv32im-single-cycle/docs/experiments/alu/verification.md)
- [指令译码与控制单元设计规范](rv32im-single-cycle/docs/specifications/instruction_decoder.md)
- [指令译码控制信号表](rv32im-single-cycle/docs/specifications/instruction_decoder_control_table.md)
- [指令译码验证记录](rv32im-single-cycle/docs/experiments/instruction_decoder/verification.md)
- [分支比较单元设计规范](rv32im-single-cycle/docs/specifications/branch_unit.md)
- [分支比较单元验证记录](rv32im-single-cycle/docs/experiments/branch_unit/verification.md)
- [下一 PC 控制设计规范](rv32im-single-cycle/docs/specifications/next_pc_logic.md)
- [下一 PC 控制验证记录](rv32im-single-cycle/docs/experiments/next_pc_logic/verification.md)
- [数据存储器（DMEM）设计规范](rv32im-single-cycle/docs/specifications/data_memory.md)
- [数据存储器（DMEM）验证记录](rv32im-single-cycle/docs/experiments/data_memory/verification.md)
- [访存单元（LSU）设计规范](rv32im-single-cycle/docs/specifications/load_store_unit.md)
- [访存单元（LSU）验证记录](rv32im-single-cycle/docs/experiments/load_store_unit/verification.md)
- [RV32I Core 实际集成架构](rv32im-single-cycle/docs/architecture/rv32i_core_integration.md)
- [RV32I Core 集成设计规范](rv32im-single-cycle/docs/specifications/rv32i_core.md)
- [RV32I Core 集成验证记录](rv32im-single-cycle/docs/experiments/rv32i_core/verification.md)
- [乘除法单元（MDU）设计规范](rv32im-single-cycle/docs/specifications/mdu.md)
- [乘除法单元（MDU）验证记录](rv32im-single-cycle/docs/experiments/mdu/verification.md)
- [RV32IM Core 实际集成架构](rv32im-single-cycle/docs/architecture/rv32im_core_integration.md)
- [RV32IM Core 集成设计规范](rv32im-single-cycle/docs/specifications/rv32im_core.md)
- [RV32IM Core 集成验证记录](rv32im-single-cycle/docs/experiments/rv32im_core/verification.md)
- [PYNQ-Z2 FPGA 实际架构](rv32im-single-cycle/docs/architecture/pynq_z2_implementation.md)
- [PYNQ-Z2 顶层规范](rv32im-single-cycle/docs/specifications/pynq_z2_top.md)
- [RV32IM 最终控制信号表](rv32im-single-cycle/docs/specifications/rv32im_instruction_decoder_control_table.md)
- [系统验证与 FPGA 实现记录](rv32im-single-cycle/docs/experiments/pynq_z2/verification.md)
- [PYNQ-Z2 上板操作说明](rv32im-single-cycle/docs/experiments/pynq_z2/board_programming.md)
- [Lab 01 实际上板验证记录](rv32im-single-cycle/docs/experiments/pynq_z2/board_validation.md)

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
