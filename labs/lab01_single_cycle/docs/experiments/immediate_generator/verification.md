# 立即数生成器（ImmGen）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现及变更

独立 immediate_generator 根据 3 位 imm_sel，从 32 位 instr 中提取 I、S、B、U、J 型立即数，并输出 32 位 imm。五种格式使用固定的位拼接及符号扩展；B/J 的 imm[0] 为零，U 的 imm[11:0] 为零。IMM_NONE、保留选择值以及 RTL 仿真中的未知选择均返回零。模块为纯组合逻辑，无 clk、rst 或状态寄存器。

v0.1 架构原有 imm_sel 信号尚未定义数值编码。本次新增 imm_sel_pkg，确定 IMM_NONE=0、IMM_I=1、IMM_S=2、IMM_B=3、IMM_U=4、IMM_J=5，6 和 7 为保留值。后续 Decoder 应导入该包以共享相同控制编码。

立即数拼接对应 RISC-V 标准的 [RV32I 立即数编码](https://docs.riscv.org/reference/isa/unpriv/rv32)。

- [RTL](../../../../../rtl/common/immediate/immediate_generator.sv)
- [共享立即数选择编码](../../../../../rtl/common/packages/imm_sel_pkg.sv)
- [设计规范](../../specifications/immediate_generator.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/immediate_generator_tb.sv)
- [v0.1 单周期数据通路](../../architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)

| 文件（相对仓库根目录） | 内容 |
|---|---|
| rtl/common/packages/imm_sel_pkg.sv | 为后续 Decoder 提供共享立即数选择编码 |
| rtl/common/immediate/immediate_generator.sv | 五种格式的组合生成及选择 |
| verification/cores/single_cycle/tb/immediate_generator_tb.sv | 205 项立即数和控制编码自检 |
| scripts/simulation/single_cycle/run_immgen_tb.sh | Icarus 编译、仿真、VCD 保存 |
| scripts/simulation/single_cycle/run_immgen_xsim.sh、immgen_wave.tcl | XSim 仿真及 WDB/WCFG 保存 |
| scripts/synthesis/single_cycle/run_immgen_synth.sh、synth_immgen.tcl | XC7Z020 独立综合及报告 |
| docs/specifications/immediate_generator.md | 立即数位映射、控制编码、接口及行为规范 |
| docs/experiments/immediate_generator/ | 实际仿真、资源、时序报告及 VCD 采样 |

根目录及架构目录的中英文 README 增加立即数生成器入口。已有 IMEM、PC、取指集成及 RF 的 RTL、测试、脚本和原始实验记录保持原样。

## 2. 功能仿真

从仓库根目录实际执行：

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_immgen_tb.sh | Icarus Verilog 11.0 | 205/205 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_immgen_xsim.sh | Vivado XSim 2024.1.1 | 205/205 | 0 | 0 |

两种仿真器均输出 `PASS: all 205 immediate generator checks passed.`，逐项确认 001–205 的 PASS 标记。Icarus 编译日志为空，XSim 编译及展开成功。Testbench 等待组合逻辑传播 1 ns 后检查结果，另等待 1 ns 再变更输入，仿真在 410 ns 结束。

| 用例 | 验证内容 |
|---|---|
| 001–010 | I 型零、正负边界、ADDI、LW、JALR、移位指令原始立即数字段 |
| 011–016 | S 型零、正负边界及 SW/SH/SB 字段重组 |
| 017–024 | B 型零、偶数正负边界、imm[11] 独立字段、混合位偏移 |
| 025–030 | U 型零、上下界、LUI、AUIPC 及低 12 位补零 |
| 031–038 | J 型零、偶数正负边界、imm[11]、imm[19] 和混合负偏移 |
| 039–062 | I 型 12 个有效立即数位的 walking-one / walking-zero |
| 063–086 | S 型 12 个有效立即数位的 walking-one / walking-zero |
| 087–110 | B 型 12 个编码立即数位的 walking-one / walking-zero |
| 111–150 | U 型 20 个编码立即数位的 walking-one / walking-zero |
| 151–190 | J 型 20 个编码立即数位的 walking-one / walking-zero |
| 191–198 | 同一 instruction 切换五种格式、IMM_NONE 及保留选择值 |
| 199–205 | 全 1 指令的无立即数选择、X/Z 选择值和恢复合法选择 |

控制编码断言独立核对六个常量的数值。共 38 项定向指令测试、152 项逐位测试以及 15 项选择切换、默认值与恢复检查。逐位测试使用编码函数构造指令，并使用算术移位参考模型计算符号扩展结果。

原始日志副本：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

以下路径相对于仓库根目录，为本地 build/ 产物，可使用仿真脚本重新生成。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/immediate_generator/iverilog/run.PtaTq6Xq/immediate_generator_tb.vcd` | 53759 |
| WDB | `build/legacy/single_cycle/immediate_generator/xsim/run.eCpAObBq/immediate_generator_tb.wdb` | 19377 |
| WCFG | `build/legacy/single_cycle/immediate_generator/xsim/run.eCpAObBq/immediate_generator_tb.wcfg` | 2738 |
| VCD 采样结果 | [vcd_samples.csv](vcd_samples.csv) | 205 条 |

独立解析 VCD 全部 411 个时间点，使用移位、掩码与有符号算术模型检查 imm_i、imm_s、imm_b、imm_u、imm_j 五个组合候选值和最终选择结果。全部 205 组采样均与两个模拟器的自检日志相符。对 B/J 输出逐项确认最低位为零。

关键实测数据如下，指令及立即数为十六进制。

| 用例 | 时间（ns） | imm_sel | instr | imm |
|---|---:|---|---|---|
| 003 | 5 | 001 | 7FF00093 | 000007FF |
| 004 | 7 | 001 | 80000093 | FFFFF800 |
| 013 | 25 | 010 | 80312023 | FFFFF800 |
| 019 | 37 | 011 | 7E208FE3 | 00000FFE |
| 020 | 39 | 011 | 80208063 | FFFFF000 |
| 022 | 43 | 011 | 002090E3 | 00000800 |
| 027 | 53 | 100 | 7FFFF0B7 | 7FFFF000 |
| 028 | 55 | 100 | 800000B7 | 80000000 |
| 033 | 65 | 101 | 7FFFF0EF | 000FFFFE |
| 034 | 67 | 101 | 800000EF | FFF00000 |
| 036 | 71 | 101 | 001000EF | 00000800 |
| 191 | 381 | 001 | D3A56F81 | FFFFFD3A |
| 192 | 383 | 010 | D3A56F81 | FFFFFD3F |
| 193 | 385 | 011 | D3A56F81 | FFFFFD3E |
| 194 | 387 | 100 | D3A56F81 | D3A56000 |
| 195 | 389 | 101 | D3A56F81 | FFF5653A |
| 196 | 391 | 000 | D3A56F81 | 00000000 |
| 200 | 399 | 110 | FFFFFFFF | 00000000 |
| 201 | 401 | 111 | FFFFFFFF | 00000000 |
| 204 | 407 | xxx | FFFFFFFF | 00000000 |
| 205 | 409 | 001 | 00500093 | 00000005 |

用例 003–004、019–020 和 033–034 验证 I、B、J 的正负边界。用例 191–196 证明 instruction 保持不变时，imm_sel 切换可立即选择对应格式。用例 200–205 验证未定义选择输出零及恢复合法选择。

从仓库根目录打开波形：

```bash
gtkwave build/legacy/single_cycle/immediate_generator/iverilog/run.PtaTq6Xq/immediate_generator_tb.vcd
xsim build/legacy/single_cycle/immediate_generator/xsim/run.eCpAObBq/immediate_generator_tb.wdb -gui \
  -view build/legacy/single_cycle/immediate_generator/xsim/run.eCpAObBq/immediate_generator_tb.wcfg
```

## 4. FPGA 独立综合

从仓库根目录实际执行：

```bash
bash scripts/synthesis/single_cycle/run_immgen_synth.sh
```

Vivado 2024.1.1 对 immediate_generator 执行 `synth_design -mode out_of_context -part xc7z020clg400-1`，脚本退出码 0。

| 资源 | 使用量 | 器件可用量 | 占比 |
|---|---:|---:|---:|
| Slice LUTs（逻辑 LUT） | 32 | 53200 | 0.06% |
| LUT as Memory | 0 | 17400 | 0.00% |
| Slice Registers / FF | 0 | 106400 | 0.00% |
| Latch | 0 | 106400 | 0.00% |
| BRAM Tile | 0 | 140 | 0.00% |
| DSP | 0 | 220 | 0.00% |

最终综合网表由 7 个 LUT4、24 个 LUT5 与 1 个 LUT6 组成。符号扩展和立即数字段重组通过静态连线及选择逻辑完成，未产生任何寄存器或存储器。

综合报告 0 errors、0 critical warnings、15 warnings。14 项 Synth 8-7129 警告分别在两个综合阶段报告 instr[6:0] 无负载，符合本模块只处理立即数字段、opcode 由外部 Decoder 处理的设计。另 1 项 Synth 8-7080 为并行综合条件未满足。

| 时序项目 | 实际结果 |
|---|---|
| 最大无约束路径（慢工艺角，综合后估计） | 2.070 ns |
| 路径 | imm_sel[2] → imm[0] |
| 逻辑级数 | 1 |
| 逻辑延迟 | 0.124 ns |
| 连线估计延迟 | 1.946 ns |
| WNS / TNS | 无用户时序约束，报告显示 inf / 0.000 |

上述为无用户时序约束的未布局布线综合网表路径估计。整核的时钟周期及布局布线后时序需在后续集成时验证。

- [综合原始日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [含无约束路径的时序报告](logs/timing_summary.rpt)
- [设计属性](logs/design_properties.rpt)
- 本地综合 checkpoint：`build/legacy/single_cycle/immediate_generator/synth/run.aFbSK2P7/immediate_generator_synth.dcp`（12222 字节）

## 5. 验收及后续

立即数生成器 RTL、共享选择编码、自检式 Testbench、205 项行为检查、波形、设计规范和 XC7Z020 独立综合均已完成。建议后续开发 Instruction Decoder（指令译码器），直接使用 imm_sel_pkg 的控制编码接入 ImmGen，并根据译码结果选择对应立即数格式。当前等待用户审核。
