[English](README.md) | [简体中文](README.zh-CN.md)

# RISC-V Core

目标 FPGA 为 PYNQ-Z2（XC7Z020）。各微架构独立实现，公共 RTL 模块逐步复用至 `common/rtl/`。

## 微架构路线

| 微架构 | 状态 |
|---|---|
| [RV32IM 单周期](rv32im-single-cycle/README.zh-CN.md) | 当前开发，指令存储器（IMEM）行为验证及独立综合通过 |
| RV32IM 多周期 | 规划中 |
| RV32IM 流水线 | 规划中 |
| RV64IM 流水线 | 规划中 |

## 当前实现

- [系统架构 v0.1](rv32im-single-cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [单周期数据通路 v0.1](rv32im-single-cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)
- [指令存储器（IMEM）设计规范](rv32im-single-cycle/docs/specifications/instruction_memory.md)
- [指令存储器（IMEM）验证记录](rv32im-single-cycle/docs/experiments/instruction_memory/verification.md)

指令存储器（IMEM）在两种仿真器上分别通过 40 项行为自检，Icarus 额外正确拒绝三种非法参数配置。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，IMEM 测试镜像使用 22 个逻辑 LUT、0 个 FF、0 个 BRAM。整核时序待验证。

[仓库开发规范](AGENTS.md)

[指令存储器原始交接文档](docs/handoffs/instruction_memory_handoff.md)
