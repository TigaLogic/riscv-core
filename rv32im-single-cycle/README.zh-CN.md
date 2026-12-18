[English](README.md) | [简体中文](README.zh-CN.md)

# RV32IM 单周期 CPU

## 指令存储器（IMEM）

面向 RV32IM Single-Cycle Architecture v0.1 的独立指令 ROM，目标板为 PYNQ-Z2（XC7Z020）。默认容量为 256 × 32 bit（1 KiB）。异步取指使用 32 位字节地址，输出 32 位指令，并对非对齐或越界访问置位访问故障信号。支持配置对齐的基地址、正数深度和可选的按字组织的十六进制初始化文件。未初始化的存储字为零。

- [系统架构 v0.1](docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [单周期数据通路 v0.1](docs/architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)
- [可编辑架构图](docs/architecture/RV32IM_Architecture_v0.1.drawio)
- [RTL](rtl/memory/instruction_memory.sv)
- [接口与设计规范](docs/specifications/instruction_memory.md)
- [自检式测试平台](verification/tb/instruction_memory_tb.sv)
- [实际验证记录](docs/experiments/instruction_memory/verification.md)

## 运行

安装 Icarus Verilog 后，在 rv32im-single-cycle 目录运行：

```bash
bash scripts/run_imem_tb.sh
```

Vivado XSim 仿真与独立模块综合：

```bash
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/run_imem_xsim.sh
bash scripts/run_imem_synth.sh
```

脚本通过自身路径定位源码。生成的波形和工具产物位于 `build/`，精选日志位于 `docs/experiments/instruction_memory/`。

## 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过四种存储器配置下的全部 40 项行为自检。Icarus 额外正确拒绝三种非法参数配置。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过。256 字测试镜像使用 22 个逻辑 LUT、0 个 FF、0 个 BRAM。独立组合模块无用户时序约束，WNS/TNS 为 NA，整核时序待验证。组合读取为当前单周期架构要求。
