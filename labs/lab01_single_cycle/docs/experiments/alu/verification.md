# 算术逻辑单元（ALU）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现及变更

ALU 接收 XLEN 位 a、b 和 4 位 alu_op，输出 XLEN 位 alu_result。XLEN 默认为 32，支持 ADD、SUB、AND、OR、XOR、SLL、SRL、SRA、SLT、SLTU 十种运算。运算为纯组合逻辑，乘除法由架构中的独立 MDU 负责。

ADD 和 SUB 保留低 XLEN 位；有符号及无符号比较分别按二补码和无符号数值执行，SRA 复制符号位。移位量由 XLEN 自动确定，RV32 使用 b[4:0]，符合 [RV32I 整数运算规范](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html)。模块不含条件标志或状态寄存器。

新增 alu_op_pkg 定义共享控制编码。ALU_ADD/SUB/AND/OR/XOR/SLL/SRL/SRA/SLT/SLTU 分别为十六进制 0/8/7/6/4/1/5/D/2/3，低三位与对应 RV32I funct3 一致，后续 Decoder 在校验操作码和功能位后直接复用这些常量。保留选择值输出零。

- [ALU RTL](../../../../../rtl/common/alu/alu.sv)
- [共享 ALU 控制编码](../../../../../rtl/common/packages/alu_op_pkg.sv)
- [设计规范](../../specifications/alu.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/alu_tb.sv)
- [v0.1 单周期数据通路](../../architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)

| 文件（相对仓库根目录） | 内容 |
|---|---|
| rtl/common/packages/alu_op_pkg.sv | 共享 ALU 操作选择编码 |
| rtl/common/alu/alu.sv | 参数化整数算术逻辑单元 |
| verification/cores/single_cycle/tb/alu_tb.sv | 四种位宽、1534 项自检 |
| scripts/simulation/single_cycle/run_alu_tb.sh | Icarus 编译、功能仿真及 VCD |
| scripts/simulation/single_cycle/run_alu_xsim.sh、alu_wave.tcl | XSim 自检及 WDB/WCFG |
| scripts/synthesis/single_cycle/run_alu_synth.sh、synth_alu.tcl | 默认 32 位 XC7Z020 独立综合、资源及时序路径报告 |
| docs/specifications/alu.md | 接口、运算语义、移位参数和控制编码 |
| docs/experiments/alu/ | 实际仿真、综合、路径报告及 VCD 采样 |

根目录及架构目录中英文 README 均增加 ALU 入口。已完成的其他模块、原始架构图和历史验证数据保持原样。

## 2. 功能仿真

从仓库根目录实际执行：

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_alu_tb.sh | Icarus Verilog 11.0 | 1534/1534 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_alu_xsim.sh | Vivado XSim 2024.1.1 | 1534/1534 | 0 | 0 |

两种仿真器均输出 `PASS: all 1534 ALU checks passed.`，全部 PASS 标记逐项核对通过。每项检查同时比较 XLEN=32、64、5、1 的四个实例，32 位是当前架构的实现配置，其余仅用于模块参数检查。Testbench 在每个激励后等待 1 ns 检查，并再等待 1 ns 变更输入，最终于 3068 ns 结束。

| 用例 | 覆盖内容 |
|---|---|
| 0001–0007 | ADD 零、混合数据、无符号进位、有符号正负溢出、64 位边界 |
| 0008–0014 | SUB 借位、混合数据、正负溢出、相等及跨 32 位边界 |
| 0015–0023 | AND/OR/XOR，全零、全一、交替位、相同及混合数据 |
| 0024–0039 | SLL/SRL/SRA 零移位、31/32/63 边界、逻辑零填充、算术符号填充 |
| 0040–0052 | SLT/SLTU 相等、正负值、最大最小值及 64 位边界 |
| 0053–0244 | SLL、SRL、SRA 各扫描 0–63，覆盖不同 XLEN 的移位掩码 |
| 0245–1524 | 十种运算各 128 组确定种子的 64 位随机操作数 |
| 1525–1534 | 六种保留控制码、X/Z 控制值及恢复合法运算 |

52 项定向 RV32 测试采用独立明确的期望常量。192 项移位扫描以及 1280 项随机测试采用 64 位掩码参考模型；有符号比较通过翻转符号位后进行无符号比较，算术右移采用明确的高位填充来构造期望值。随机序列由 xorshift64 产生，种子固定为 0xD1B54A32CAFE0249，便于不同模拟器重现完全相同的输入。

Icarus 编译日志为空。原始日志副本：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

以下路径相对于仓库根目录，为本地构建产物，可通过仿真脚本重新生成。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/alu/iverilog/run.pjD8ejd4/alu_tb.vcd` | 895879 |
| WDB | `build/legacy/single_cycle/alu/xsim/run.uBCD6aN6/alu_tb.wdb` | 207061 |
| WCFG | `build/legacy/single_cycle/alu/xsim/run.uBCD6aN6/alu_tb.wcfg` | 2291 |
| VCD 采样结果 | [vcd_samples.csv](vcd_samples.csv) | 1534 条 |

独立解析 VCD 的全部 3069 个时间点，以任意精度整数算术、位掩码和有符号数值转换检查四种位宽的输入、运算输出及内部有效移位量。1534 组采样均与两个模拟器的自检日志逐项一致。

以下为部分实测 RV32 数据。

| 用例 | 运算 | a（低 32 位） | b（低 32 位） | 32 位结果 |
|---|---|---|---|---|
| 0003 | ADD | FFFFFFFF | 00000001 | 00000000 |
| 0004 | ADD | 7FFFFFFF | 00000001 | 80000000 |
| 0010 | SUB | 80000000 | 00000001 | 7FFFFFFF |
| 0011 | SUB | 7FFFFFFF | FFFFFFFF | 80000000 |
| 0025 | SLL | 00000001 | 0000001F | 80000000 |
| 0026 | SLL | 00000001 | 00000020 | 00000001 |
| 0035 | SRA | 80000000 | 00000001 | C0000000 |
| 0036 | SRA | 80000000 | 0000001F | FFFFFFFF |
| 0043 | SLT | 80000000 | 7FFFFFFF | 00000001 |
| 0050 | SLTU | 80000000 | 7FFFFFFF | 00000000 |
| 1534 | ADD | 00000005 | 00000007 | 0000000C |

用例 0003–0011 验证溢出及借位截断。用例 0025–0026 验证 RV32 的低五位移位掩码；相同用例中的 64 位 SLL 32 返回 0x0000000100000000。用例 0043、0050 的相同输入获得不同的有符号和无符号比较结果。

从仓库根目录打开实际波形：

```bash
gtkwave build/legacy/single_cycle/alu/iverilog/run.pjD8ejd4/alu_tb.vcd
xsim build/legacy/single_cycle/alu/xsim/run.uBCD6aN6/alu_tb.wdb -gui \
  -view build/legacy/single_cycle/alu/xsim/run.uBCD6aN6/alu_tb.wcfg
```

## 4. FPGA 独立综合及组合路径分析

从仓库根目录实际执行：

```bash
bash scripts/synthesis/single_cycle/run_alu_synth.sh
```

Vivado 2024.1.1 对默认 XLEN=32 的 alu 执行 `synth_design -mode out_of_context -part xc7z020clg400-1`，脚本退出码 0。

| 资源 | 使用量 | 器件可用量 | 占比 |
|---|---:|---:|---:|
| Slice LUTs（逻辑 LUT） | 420 | 53200 | 0.79% |
| LUT as Memory | 0 | 17400 | 0.00% |
| Slice Registers / FF | 0 | 106400 | 0.00% |
| Latch | 0 | 106400 | 0.00% |
| CARRY4 | 24 | — | — |
| DSP | 0 | 220 | 0.00% |
| BRAM Tile | 0 | 140 | 0.00% |

综合阶段 RTL Component Statistics 报告两个 32 位加法结构，最终原语统计为 24 个 CARRY4、73 个 LUT2、38 个 LUT3、85 个 LUT4、74 个 LUT5 和 240 个 LUT6（合计 510 个 LUT 原语）。资源报告经 LUT 合并调整后为 420 个 Slice LUT。加减、比较、移位和结果选择均由组合逻辑及 FPGA 专用进位链实现。未推断 DSP、RAM、FF 或锁存器。

综合报告 0 errors、0 critical warnings、1 warning（Synth 8-7080，并行综合条件未满足）。

| 路径（输入至输出） | 综合后估计延迟 | 逻辑延迟 | 连线估计延迟 | 逻辑级数 |
|---|---:|---:|---:|---|
| a[1] → alu_result[31] | 5.135 ns | 2.113 ns | 3.022 ns | 11（8 个 CARRY4、3 个 LUT） |
| b[1] → alu_result[27] | 5.026 ns | 2.004 ns | 3.022 ns | 10（7 个 CARRY4、3 个 LUT） |
| a[31] → alu_result[13] | 4.965 ns | 0.522 ns | 4.443 ns | 4 个 LUT |
| b[3] → alu_result[16] | 4.965 ns | 0.522 ns | 4.443 ns | 4 个 LUT |

最长报告路径位于完整的 32 位进位传播链及结果选择逻辑中，经过 8 个 CARRY4；连线估计用时约占总延迟的 58.851%。此外，经过 4 级 LUT 的路径估计也接近最长路径，其延迟主要来自连线估计。加减进位逻辑与移位、结果选择网络属于后续整核布局布线时需要关注的组合路径。

v0.1 当前没有规定独立 ALU 时钟或 I/O 时序约束，WNS / TNS 报告显示 inf / 0.000。上述 5.135 ns 为慢工艺角下、未布局布线综合网表的最大无约束输入至输出路径估计，最终时序需在整核集成、约束及实现后验证。

- [综合原始日志](logs/vivado_synth.txt)
- [资源利用率及原语报告](logs/utilization.rpt)
- [含无约束路径的时序报告](logs/timing_summary.rpt)
- [组合路径时序明细](logs/combinational_timing.rpt)
- [设计属性](logs/design_properties.rpt)
- 本地综合 checkpoint：`build/legacy/single_cycle/alu/synth/run.tUwLS6cg/alu_synth.dcp`（68313 字节）

## 5. 验收及后续

ALU RTL、共享控制编码、自检式 Testbench、1534 项行为检查、波形、设计规范及默认位宽的 XC7Z020 独立综合均已完成。建议后续开发 Instruction Decoder（指令译码器），复用已定义的 alu_op_pkg 和 imm_sel_pkg，将十种整数运算控制和立即数选择接入执行数据通路。当前等待用户审核。
