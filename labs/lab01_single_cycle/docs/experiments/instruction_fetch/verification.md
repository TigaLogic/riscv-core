# 取指集成（Instruction Fetch）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. 实现及变更

取指逻辑复用已验证的 program_counter 和 instruction_memory。core 侧 instruction_fetch 包含 PC+4 顺序地址生成、组合有效性门控和同步停止状态，instruction_fetch_top 将其与独立 IMEM 实例通过现有字节地址、读数据和访问故障接口连接。

PC 正常取指时在上升沿加 4，禁用或故障时保持。IMEM 当前地址故障立即阻断 PC 更新，下一上升沿锁存 halted。停止状态独立于取指使能，只有同步复位可清除。顺序取指阶段将合法地址的指令字作为原始 32 位数据交付，不进行指令解码。

- [core 侧 RTL](../../../../../rtl/cores/rv32/single_cycle/core/instruction_fetch.sv)
- [独立 IMEM 连接顶层](../../../../../rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv)
- [架构映射](../../architecture/instruction_fetch.md)
- [设计规范](../../specifications/instruction_fetch.md)
- [自检式集成 Testbench](../../../../../verification/cores/single_cycle/tb/instruction_fetch_tb.sv)

| 文件（相对仓库根目录） | 内容 |
|---|---|
| rtl/cores/rv32/single_cycle/core/instruction_fetch.sv | PC+4、取指有效门控及停止寄存器 |
| rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv | 取指 core 与 IMEM 独立实例连接 |
| verification/cores/single_cycle/tb/instruction_fetch_tb.sv | 314 项集成自检，复用已有 hex 镜像 |
| scripts/simulation/single_cycle/run_fetch_tb.sh | Icarus 编译、仿真、VCD 保存及结果检查 |
| scripts/simulation/single_cycle/run_fetch_xsim.sh、fetch_wave.tcl | XSim 仿真和 WDB/WCFG 保存 |
| scripts/synthesis/single_cycle/run_fetch_synth.sh、synth_fetch.tcl | XC7Z020 集成综合及层次资源、时序报告 |
| docs/architecture/instruction_fetch.md | v0.1 对应的取指架构映射 |
| docs/specifications/instruction_fetch.md | core 侧、顶层接口与行为规范 |
| docs/experiments/instruction_fetch/ | 实际日志、资源及时序报告、VCD 实测样本 |

根目录及架构目录的中英文 README 增加了取指集成入口。原 v0.1 架构图、PC 和 IMEM 的 RTL、接口、测试平台、镜像、脚本及实验记录保持原样。

## 2. 功能仿真

从仓库根目录实际执行：

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_fetch_tb.sh | Icarus Verilog 11.0 | 314/314 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_fetch_xsim.sh | Vivado XSim 2024.1.1 | 314/314 | 0 | 0 |

两种仿真器均输出 `PASS: all 314 instruction fetch checks passed.`，逐项检查了 001–314 的 PASS 标记。使用 10 ns 周期功能激励，仿真在 2906 ns 结束。编译、展开和仿真均完成，Icarus 编译日志为空。

| 实例 | 深度（字） | IMEM 基地址 | 复位向量 | 镜像 |
|---|---:|---|---|---|
| dut | 256 | 0x00000000 | 0x00000000 | imem_test.hex |
| dut_relocated | 3 | 0x00001000 | 0x00001000 | imem_small_test.hex |
| dut_top | 3 | 0xFFFFFFF4 | 0xFFFFFFF8 | imem_small_test.hex |
| dut_misaligned | 3 | 0x00001000 | 0x00001002 | imem_small_test.hex |
| dut_external | — | 外部模拟接口 | 0x00000000 | 固定数据 0xA5A55A5A、可变故障信号 |

| 用例 | 验证内容 |
|---|---|
| 001–005 | 各实例同步复位及未对齐的复位向量 |
| 006–019 | 禁用保持、顺序更新、暂停恢复、非零 PC 同步复位优先级及下降沿保持 |
| 020–275 | 默认镜像全 256 字顺序取指，包括合法零字及最后合法字 |
| 276–284 | 首次越界、禁用期间故障锁存、重新使能仍停止、故障复位恢复 |
| 285–291 | 非二次幂深度、非零基地址、越界及复位恢复 |
| 292–296 | 高位复位向量、最高合法字节对齐地址、32 位加法回绕后的访问故障及恢复 |
| 297–303 | 未对齐地址故障与使能独立性、复位重新触发故障 |
| 304–314 | 外部 IMEM 接口、立即门控、上升沿锁存停止、故障消失后仍保持、复位恢复 |

原始日志副本：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

本地 build/ 产物路径相对于仓库根目录，可通过仿真脚本重新生成。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/instruction_fetch/iverilog/run.eVROTSl2/instruction_fetch_tb.vcd` | 62122 |
| WDB | `build/legacy/single_cycle/instruction_fetch/xsim/run.1p7dRQ28/instruction_fetch_tb.wdb` | 101894 |
| WCFG | `build/legacy/single_cycle/instruction_fetch/xsim/run.1p7dRQ28/instruction_fetch_tb.wcfg` | 9290 |
| VCD 采样结果 | [vcd_samples.csv](vcd_samples.csv) | 314 条 |

解析了 VCD 全部 918 个时间点，从首次同步复位后按上升沿和独立的地址范围、指令镜像及停止状态模型验证五个实例的 PC、instr、fetch_valid、imem_access_fault 和 halted。291 个上升沿及 314 组自检采样全部一致，两个仿真器的自检输出数值逐项一致。

以下为关键实测记录（valid/fault/halted 为三项独立信号，PC 和指令为十六进制）。

| 用例 | 时间（ns） | 实例 | PC | instr | valid | fault | halted |
|---|---:|---|---|---|---:|---:|---:|
| 025 | 136 | dut | 00000014 | 00000000 | 1 | 0 | 0 |
| 275 | 2636 | dut | 000003FC | 00000013 | 1 | 0 | 0 |
| 276 | 2646 | dut | 00000400 | 00000000 | 0 | 1 | 0 |
| 277 | 2652 | dut | 00000400 | 00000000 | 0 | 1 | 0 |
| 280 | 2666 | dut | 00000400 | 00000000 | 0 | 1 | 1 |
| 282 | 2676 | dut | 00000000 | 00500093 | 0 | 0 | 0 |
| 288 | 2726 | dut_relocated | 0000100C | 00000000 | 0 | 1 | 0 |
| 294 | 2786 | dut_top | 00000000 | 00000000 | 0 | 1 | 0 |
| 301 | 2836 | dut_misaligned | 00001002 | 00000000 | 0 | 1 | 0 |
| 306 | 2868 | dut_external | 00000004 | A5A55A5A | 0 | 1 | 0 |
| 308 | 2876 | dut_external | 00000004 | A5A55A5A | 0 | 1 | 1 |
| 309 | 2878 | dut_external | 00000004 | A5A55A5A | 0 | 0 | 1 |
| 313 | 2902 | dut_external | 00000000 | A5A55A5A | 1 | 0 | 0 |

用例 275–282 验证最后合法字取指、首个错误地址抑制推进并保留该地址，禁用期间故障继续有效，复位清除停止并恢复初始 PC。用例 306–309 验证外部故障即时阻断取指，在上升沿锁存停止，之后即使故障信号消失仍保持停止。

从仓库根目录打开实际波形：

```bash
gtkwave build/legacy/single_cycle/instruction_fetch/iverilog/run.eVROTSl2/instruction_fetch_tb.vcd
xsim build/legacy/single_cycle/instruction_fetch/xsim/run.1p7dRQ28/instruction_fetch_tb.wdb -gui \
  -view build/legacy/single_cycle/instruction_fetch/xsim/run.1p7dRQ28/instruction_fetch_tb.wcfg
```

## 4. FPGA 集成综合

从仓库根目录实际执行：

```bash
bash scripts/synthesis/single_cycle/run_fetch_synth.sh
```

Vivado 2024.1.1 对 instruction_fetch_top 执行 `synth_design -mode out_of_context -part xc7z020clg400-1`。RESET_VECTOR=0、DEPTH_WORDS=256、BASE_ADDR=0，INIT_FILE 绑定 imem_test.hex，日志确认初始化文件读取成功。脚本退出码 0。

| 资源 | 使用量 | 器件可用量 | 占比 |
|---|---:|---:|---:|
| Slice LUTs（逻辑 LUT） | 19 | 53200 | 0.04% |
| Slice Registers / FF | 31 | 106400 | 0.03% |
| CARRY4 | 8 | — | — |
| BRAM Tile | 0 | 140 | 0.00% |
| DSP | 0 | 220 | 0.00% |

综合网表含 31 个 FDRE、8 个 CARRY4 及 24 个 LUT 原语；资源报告对 LUT 合并进行调整，计为 19 个 Slice LUT。层次报告显示 PC 寄存器 30 个 FF 与 halted 寄存器 1 个 FF。默认复位向量为零且顺序步进为 4，PC 的最低两位恒为零，因此综合优化了对应的寄存器。综合对层次执行跨边界优化，IMEM 的组合逻辑被优化进重建层次，逻辑 RTL 仍为 core 取指与 IMEM 两个独立实例。资源结果对应默认测试程序镜像和参数配置，程序镜像改变后用量可能变化。

综合阶段报告 0 errors、0 critical warnings、20 warnings。1 项为并行综合条件未满足（Synth 8-7080），19 项为 instr 输出位恒零（Synth 8-3917），与所载 IMEM 测试镜像的常量位一致。时序报告另有两项 OOC 时钟源及 HD.CLK_SRC 未配置警告（Timing 38-493、38-242）。

| 时序项目 | 实际结果 |
|---|---|
| 最大无约束路径（慢工艺角，综合后估计） | 4.618 ns |
| 路径 | fetch_unit/pc_reg/pc_reg[30]/C → fetch_valid |
| 逻辑延迟 | 1.061 ns |
| 连线估计延迟 | 3.557 ns |
| WNS / TNS | 无用户时序约束，报告显示 inf / 0.000 |

v0.1 尚未规定该集成模块的时钟及 I/O 时序约束。上述路径为未布局布线的无约束估计，整核时钟频率与时序收敛需要后续集成实现验证。

- [综合原始日志](logs/vivado_synth.txt)
- [资源报告](logs/utilization.rpt)
- [层次资源报告](logs/hierarchical_utilization.rpt)
- [含无约束路径的时序报告](logs/timing_summary.rpt)
- [设计属性](logs/design_properties.rpt)
- 本地综合 checkpoint：`build/legacy/single_cycle/instruction_fetch/synth/run.8DQ89Bcb/instruction_fetch_synth.dcp`（23251 字节）

## 5. 验收及后续

取指集成 RTL、自检式 Testbench、全部 314 项功能检查、波形、架构与设计规范及 XC7Z020 集成综合均已完成。建议后续独立开发 Instruction Decoder（指令译码器），再按 v0.1 逐步接入取指通路及控制逻辑。当前等待用户审核。
