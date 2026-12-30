# 程序计数器（PC）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. 实现及变更

PC 寄存器采用 v0.1 架构中的 clk、rst、pc_en、next_pc 和 pc 接口。rst 为高电平同步复位，优先于更新使能。RESET_VECTOR 为 32 位参数，默认 0x00000000。pc_en 为 0 时保持当前 PC，pc_en 为 1 且 rst 为 0 时，在 clk 上升沿锁存完整 next_pc。PC+4、分支及跳转目标生成和地址有效性检查由外部逻辑负责。

- [RTL](../../../../../rtl/common/frontend/program_counter.sv)
- [设计规范](../../specifications/program_counter.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/program_counter_tb.sv)

| 文件（相对仓库根目录） | 内容 |
|---|---|
| rtl/common/frontend/program_counter.sv | 新增 PC 寄存器 RTL |
| verification/cores/single_cycle/tb/program_counter_tb.sv | 新增两种 RESET_VECTOR 配置的 33 项自检 |
| scripts/simulation/single_cycle/run_pc_tb.sh | Icarus 编译、仿真、VCD 保存及结果检查 |
| scripts/simulation/single_cycle/run_pc_xsim.sh、pc_wave.tcl | XSim 仿真和 WDB/WCFG 保存 |
| scripts/synthesis/single_cycle/run_pc_synth.sh、synth_pc.tcl | XC7Z020 独立综合及报告 |
| docs/specifications/program_counter.md | 接口、时序和验证规范 |
| docs/experiments/program_counter/ | 本次实际日志、资源及时序报告、VCD 采样结果 |

根目录及架构目录的中英文 README 已增加 PC 模块入口。已有 IMEM RTL、测试平台、脚本及实验记录保持原样。

## 2. 功能仿真

从仓库根目录实际执行以下命令。

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_pc_tb.sh | Icarus Verilog 11.0 | 33/33 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_pc_xsim.sh | Vivado XSim 2024.1.1 | 33/33 | 0 | 0 |

两种仿真器均输出 `PASS: all 33 program counter checks passed.`。每项检查同时比较默认复位向量 0x00000000 和非零复位向量 0x81234560 的两个 DUT，仿真在 156 ns 结束。Testbench 使用 10 ns 时钟周期作为功能激励，包含超时保护及四态严格比较。

| 用例 | 验证内容 |
|---|---|
| 01–05 | 初始复位、复位优先于使能、释放复位后的禁用保持 |
| 06–13 | 上升沿更新、任意外部 next_pc、禁用和连续保持 |
| 14–19 | 重新使能、全 1、全 0、高位及未对齐地址的完整锁存 |
| 20–24 | 时钟高电平期间断言复位、下降沿保持、下一上升沿复位、持续复位 |
| 25–29 | 复位释放后更新、高电平改变 next_pc、下降沿保持及上升沿更新 |
| 30–33 | 非零 PC 在禁用状态下同步复位、最终禁用保持 |

首次运行全部通过。检查 VCD 时发现两个高电平激励与前一次采样位于同一仿真时间点，随后将这两处激励延后 1 ns，使波形中的输入状态与检查时刻一一对应。使用最终 Testbench 重新运行两个仿真器，全部 33 项再次通过。原运行目录保留在本地 build/ 下。

原始日志副本：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形检查

以下路径相对于仓库根目录，为本地 build/ 产物。仿真脚本可重新生成波形。

| 文件 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/program_counter/iverilog/run.xFPibTWF/program_counter_tb.vcd` | 4423 |
| WDB | `build/legacy/single_cycle/program_counter/xsim/run.tbIHs8wY/program_counter_tb.wdb` | 13175 |
| WCFG | `build/legacy/single_cycle/program_counter/xsim/run.tbIHs8wY/program_counter_tb.wcfg` | 1902 |
| VCD 采样结果 | [vcd_samples.csv](vcd_samples.csv) | 33 条 |

解析最终 VCD 的全部时间点。从第一次有效复位开始，按上升沿、复位及使能建立独立期望状态，并检查两个 PC 在其他时间点保持。全部 16 个上升沿以及 33 组自检采样均与预期一致。

下表为关键实测波形采样，PC 数据均为十六进制。

| 用例 | 时间（ns） | clk | rst | pc_en | next_pc | 默认 PC | 重定位 PC |
|---|---:|---:|---:|---:|---|---|---|
| 01 | 6 | 1 | 1 | 0 | DEADBEEF | 00000000 | 81234560 |
| 03 | 16 | 1 | 1 | 1 | DEADBEEF | 00000000 | 81234560 |
| 09 | 46 | 1 | 0 | 1 | 12345678 | 12345678 | 12345678 |
| 11 | 56 | 1 | 0 | 0 | FFFFFFF0 | 12345678 | 12345678 |
| 19 | 96 | 1 | 0 | 1 | 80000003 | 80000003 | 80000003 |
| 20 | 98 | 1 | 1 | 1 | CAFEBABE | 80000003 | 80000003 |
| 21 | 101 | 0 | 1 | 1 | CAFEBABE | 80000003 | 80000003 |
| 22 | 106 | 1 | 1 | 1 | CAFEBABE | 00000000 | 81234560 |
| 27 | 128 | 1 | 0 | 1 | 00000100 | A5A55A5A | A5A55A5A |
| 28 | 131 | 0 | 0 | 1 | 00000100 | A5A55A5A | A5A55A5A |
| 29 | 136 | 1 | 0 | 1 | 00000100 | 00000100 | 00000100 |

用例 20–22 证明同步复位在高电平期间和下降沿保持原值，下一上升沿才更新为各自复位向量。用例 27–29 证明 next_pc 在高电平期间改变、下降沿经过时，PC 仍保持，下一上升沿完成更新。

从仓库根目录打开实际波形：

```bash
gtkwave build/legacy/single_cycle/program_counter/iverilog/run.xFPibTWF/program_counter_tb.vcd
xsim build/legacy/single_cycle/program_counter/xsim/run.tbIHs8wY/program_counter_tb.wdb -gui \
  -view build/legacy/single_cycle/program_counter/xsim/run.tbIHs8wY/program_counter_tb.wcfg
```

## 4. FPGA 独立综合

从仓库根目录实际执行：

```bash
bash scripts/synthesis/single_cycle/run_pc_synth.sh
```

Vivado 2024.1.1 对 program_counter 使用默认 RESET_VECTOR=0x00000000 执行 `synth_design -mode out_of_context -part xc7z020clg400-1`，脚本退出码 0。

| 资源 | 使用量 | 器件可用量 | 占比 |
|---|---:|---:|---:|
| Slice LUTs | 0 | 53200 | 0.00% |
| Slice Registers / FF | 32 | 106400 | 0.03% |
| BRAM Tile | 0 | 140 | 0.00% |
| DSP | 0 | 220 | 0.00% |

综合网表由 32 个 FDRE 组成，利用 FPGA 触发器的同步复位和时钟使能，未产生 LUT。综合阶段报告 0 errors、0 critical warnings、1 warning（Synth 8-7080，并行综合条件未满足）。

v0.1 未给出 PC 单模块的时钟周期和 I/O 时序约束，本次生成无约束路径报告。报告时序警告 Timing 38-493 与 Timing 38-242 对应 OOC 时钟源及 HD.CLK_SRC 未配置，属于当前独立综合的约束条件。

| 时序项目 | 实际结果 |
|---|---|
| 最长无约束路径（慢工艺角，综合后估计） | 1.491 ns |
| 路径 | pc_reg[0]/C → pc[0] |
| 逻辑延迟 | 0.518 ns |
| 连线估计延迟 | 0.973 ns |
| WNS / TNS | 无用户约束，报告显示 inf / 0.000 |

该延迟是未布局布线的综合网表估计。整核的时钟、I/O 约束、布局布线后的延迟和时序收敛仍待后续集成验证。

- [综合原始日志](logs/vivado_synth.txt)
- [资源报告](logs/utilization.rpt)
- [含无约束路径的时序报告](logs/timing_summary.rpt)
- [设计属性](logs/design_properties.rpt)
- 本地综合 checkpoint：`build/legacy/single_cycle/program_counter/synth/run.PdOmEPjO/program_counter_synth.dcp`（11611 字节）

## 5. 验收

程序计数器 RTL、自检式 Testbench、两种配置的 33 项行为检查、波形、设计规范及默认配置 XC7Z020 独立综合均已完成。建议后续开发 PC 外部的 next_pc 选择逻辑，按 v0.1 架构独立验证 PC+4、分支及跳转目标选择。当前等待用户审核。
