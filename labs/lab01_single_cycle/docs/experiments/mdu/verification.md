# 乘除法单元（MDU）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现

mdu 为独立 32-bit 组合逻辑单元，支持 MUL、MULH、MULHSU、MULHU、DIV、DIVU、REM、REMU，mdu_op 直接沿用 RV32M funct3 编码。四种乘法共享一个 33×33 有符号乘法表达式，通过输入符号扩展和结果高低位选择实现不同符号组合。四种除法/余数运算共享一个展开的 32 级恢复除法器，先生成无符号幅值的商与余数，再按指令恢复符号。

有符号除法向零取整，余数符号随被除数。除零时商返回 FFFFFFFF、余数返回 a；INT_MIN / -1 返回 INT_MIN、余数为 0，符合 [RISC-V M 扩展规范](https://docs.riscv.org/reference/isa/unpriv/m-st-ext.html)。

- [MDU RTL](../../../../../rtl/cores/rv32/single_cycle/core/mdu.sv)
- [共享 MDU 运算编码](../../../../../rtl/common/packages/mdu_op_pkg.sv)
- [设计规范及数据通路](../../specifications/mdu.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/mdu_tb.sv)

当前单元为纯组合逻辑，ALU 与已验证的 RV32I Core RTL、接口保持原样。MDU 尚待 Core 集成。

## 2. 功能仿真

| 命令（相对仓库根目录） | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_mdu_tb.sh | Icarus Verilog 11.0 | 6181/6181 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_mdu_xsim.sh | Vivado XSim 2024.1.1 | 6181/6181 | 0 | 0 |

两种工具均于 12362 ns 结束，6181 条 PASS 日志逐项一致。

| 用例编号 | 覆盖 |
|---|---|
| 0001–0034 | 全部八种运算的明确期望结果，正负数、截断、高低位、除零、除法溢出、余数符号 |
| 0035–2082 | 16 个边界操作数的全部 256 组有序组合 × 8 种运算 |
| 2083–6178 | 512 组确定种子的随机操作数 × 8 种运算 |
| 6179–6181 | X/Z 运算控制及恢复合法运算 |

参考模型使用扩展至 64 位的有符号或无符号运算、除法和求余运算符，独立于 RTL 的 32 级除法器。随机序列采用 xorshift32，初始种子为 0x6D2B79F5；每 4 个样本分别采用均匀随机、12 位有符号小除数、2 的幂次除数和 12 位有符号小被除数，以覆盖不同商和余数分布。所有边界和随机操作数组合均执行八种控制编码。

初次仿真在定向负数 DIV 检查中发现参考模型的条件运算表达式混合 signed/unsigned 类型，导致参考值不正确。修复使用独立的 64 位 signed 临时结果赋值，保留原本明确的定向期望值和全部比较条件。参考模型修复后，两种仿真器通过。随后对除法器的各级减法位宽进行优化，最终 RTL 重新完成相同的全量自检。

原始日志：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形及独立参考核对

实际生成的本地波形，路径相对仓库根目录：

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/mdu/iverilog/run.65X6nk5e/mdu_tb.vcd` | 4004511 |
| WDB | `build/legacy/single_cycle/mdu/xsim/run.ACjeYVF1/mdu_tb.wdb` | 5024251 |
| WCFG | `build/legacy/single_cycle/mdu/xsim/run.ACjeYVF1/mdu_tb.wcfg` | 4019 |

独立 Python 整数模型解析实际 VCD 波形，对全部 6181 项采样核对操作数、控制及结果，并使用任意精度整数乘法、divmod 与符号恢复验证乘积和除法内部输出。6179 个已知运算控制采样中，逐级验证 32 个实际试算余数、减法差及除数高位条件，总计 197728 个除法级。所有结果与两个仿真器日志完全一致。

详细记录见 [vcd_samples.csv](vcd_samples.csv)。

部分实际采样：

| 用例 | 指令 | a | b | 结果 |
|---|---|---|---|---|
| 0002 | MUL | 80000000 | 00000002 | 00000000 |
| 0006 | MULH | 80000000 | 80000000 | 40000000 |
| 0008 | MULHSU | FFFFFFFF | FFFFFFFF | FFFFFFFF |
| 0009 | MULHSU | 80000000 | FFFFFFFF | 80000000 |
| 0011 | MULHU | FFFFFFFF | FFFFFFFF | FFFFFFFE |
| 0015 | DIV | FFFFFFF9 | 00000003 | FFFFFFFE |
| 0018 | DIV | 80000000 | FFFFFFFF | 80000000 |
| 0019 | DIV | FFFFFFFB | 00000000 | FFFFFFFF |
| 0026 | REM | FFFFFFF9 | 00000003 | FFFFFFFF |
| 0029 | REM | 80000000 | FFFFFFFF | 00000000 |
| 0030 | REM | 80000000 | 00000000 | 80000000 |
| 0032 | REMU | FFFFFFFF | 00000000 | FFFFFFFF |

## 4. XC7Z020 独立综合及硬件共享

Vivado 2024.1.1 使用 `bash scripts/synthesis/single_cycle/run_mdu_synth.sh` 对 mdu 执行 out-of-context 综合，目标器件 xc7z020clg400-1。最终脚本退出码 0，生成 `build/legacy/single_cycle/mdu/synth/run.suR0VTmX/mdu_synth.dcp`（395776 字节）及功能综合网表 `build/legacy/single_cycle/mdu/synth/run.suR0VTmX/mdu_synth.v`（670715 字节）。

| 资源 | 最终实际用量 | 利用率 |
|---|---:|---:|
| Slice LUTs / Logic LUTs | 1468 | 2.76% |
| Distributed RAM LUTs | 0 | 0.00% |
| FF | 0 | 0.00% |
| Latch | 0 | 0.00% |
| BRAM | 0 | 0.00% |
| DSP48E1 | 4 | 1.82% |
| CARRY4 | 189 | — |

四个 DSP48E1 实例的综合网表名称为 product、product__0、product__1、product__2，源于单一共享乘法表达式。每种乘法模式的独立路径报告均经过该共享 DSP 乘法网络。

除法器没有单独的除法或取余运算符表达式。最终 Vivado RTL Component Statistics 列出 2–33 位的三输入加法单元每种宽度各一个（共 32 个），对应单一展开的逐级减法链；此外有 4 个 32 位二输入加法单元处理幅值转换/符号恢复，以及乘法相关累加逻辑。实际功能综合网表保留 partial_remainder[2] 至 partial_remainder[32] 的单一阶段序列，首级被优化，并具有 189 个 CARRY4、4 个 DSP48E1。与共享 RTL 结构一致，未发现分别为 DIV、DIVU、REM、REMU 推断的重复除法链。

综合阶段记录 0 error、0 critical warning、1 warning（Synth 8-7080 并行综合条件未满足）。后续各模式打开同一综合网表时，Netlist 29-101 提示平坦层次下的大量原语不利于 floorplanning，当前为独立组合逻辑综合，实际资源和路径报告均已生成。

- [综合日志及 RTL Component Statistics](logs/vivado_synth.txt)
- [资源利用率](logs/utilization.rpt)
- [实际 DSP / CARRY4 单元列表](logs/hardware_structure.rpt)
- [网表属性](logs/design_properties.rpt)

### 除法器位宽优化

初版每级使用完整 33 位试减。根据已经消费的 dividend 前缀宽度，最终第 k 级仅需 k+1 位减法（含最高借位），同时检查 divisor 高位是否超出当前前缀。这样保留同一求商/余数链并减小早期级的算术规模。

| 指标 | 初版全宽试减 | 最终前缀位宽 |
|---|---:|---:|
| Slice LUTs | 2170 | 1468 |
| CARRY4 | 332 | 189 |
| DSP48E1 | 4 | 4 |
| FF | 0 | 0 |
| 全模式最长路径估计 | 103.782 ns | 108.088 ns |

LUT 用量减少 702（32.35%），CARRY4 减少 143（43.07%）。该面积优化的综合后最长路径估计增加 4.306 ns，最终选用前缀实现以降低资源消耗。两版都保持纯组合逻辑。初版综合本身成功，但首次模式路径报告脚本调用了当前 Vivado 不支持的 remove_case_analysis 命令，导致报告脚本中断。最终脚本保存干净 checkpoint，每种模式重新打开该 checkpoint 后独立设置 case analysis，全部报告成功生成。

初版实际报告：[资源利用率](logs/full_width_comparison/utilization.rpt)、[时序汇总](logs/full_width_comparison/timing_summary.rpt)、[关键路径](logs/full_width_comparison/combinational_timing.rpt)、[原始综合及报告错误日志](logs/full_width_comparison/vivado_synth.txt)。

## 5. 组合路径时序

当前已验证 RV32I Core 使用 50 MHz（20 ns）综合时钟目标。独立 MDU 为无时钟组合模块，本次在综合前读取 [20 ns input-to-output max-delay 约束](logs/mdu_clock_budget.xdc)，用同一预算分析 MDU 组合路径。综合后从同一干净 DCP 分别固定 funct3 控制，取得各运算的最长操作数到输出路径，预估值如下。

| 运算 | 数据路径延迟 | 20 ns 裕量 | 结果 |
|---|---:|---:|---|
| [MUL](logs/mul_timing.rpt) | 12.269 ns | +7.731 ns | 满足 |
| [MULH](logs/mulh_timing.rpt) | 13.369 ns | +6.631 ns | 满足 |
| [MULHSU](logs/mulhsu_timing.rpt) | 13.369 ns | +6.631 ns | 满足 |
| [MULHU](logs/mulhu_timing.rpt) | 13.225 ns | +6.775 ns | 满足 |
| [DIV](logs/div_timing.rpt) | 107.958 ns | −87.958 ns | 未满足 |
| [DIVU](logs/divu_timing.rpt) | 102.597 ns | −82.597 ns | 未满足 |
| [REM](logs/rem_timing.rpt) | 108.088 ns | −88.088 ns | 未满足 |
| [REMU](logs/remu_timing.rpt) | 103.634 ns | −83.634 ns | 未满足 |

全模式时序汇总 WNS 为 −88.088 ns，TNS 为 −2788.409 ns，32/32 输出端点超过 max-delay 预算。最长路径从 b[0] 到 mdu_result[28]，数据路径估计 108.088 ns（逻辑 41.543 ns、布线估计 66.545 ns），经过 190 级逻辑，其中 110 个 CARRY4。展开除法器的逐级依赖及符号转换主导该组合路径。保持时间不属于此无时钟模块的 max-delay 约束检查。

四种乘法路径均满足独立的 20 ns 预算，四种除/余路径均未满足。108.088 ns 仅为 MDU 独立综合估计，完整 RV32IM Core 还需考虑取指、译码、寄存器读取、结果选择和写回。完整系统的实际可用频率需在集成及布局布线后重新确定。

- [20 ns 组合时序汇总](logs/timing_summary.rpt)
- [全模式最长组合路径](logs/combinational_timing.rpt)

### 8 MHz 参考周期重新综合

执行 `bash scripts/synthesis/single_cycle/run_mdu_synth.sh 125`，在相同 RTL 和器件配置上使用 [125 ns max-delay 约束](logs/budget_125ns/mdu_clock_budget.xdc) 重新综合。Vivado 在综合前读取 XDC，并按该预算进行时序优化。125 ns 对应 8 MHz 参考周期，提供比最长组合路径更宽的独立 MDU 路径预算。

| 指标 | 原 20 ns（50 MHz） | 125 ns（8 MHz） |
|---|---:|---:|
| WNS | −88.088 ns | +16.912 ns |
| TNS | −2788.409 ns | 0.000 ns |
| 超出预算的输出端点 | 32/32 | 0/32 |
| 最长数据路径估计 | 108.088 ns | 108.088 ns |
| Logic LUT | 1468 | 1468 |
| CARRY4 | 189 | 189 |
| DSP48E1 | 4 | 4 |
| FF / Latch | 0 / 0 | 0 / 0 |

125 ns 综合后满足全部已指定的路径预算，资源用量与原综合一致。实际 checkpoint 位于 `build/legacy/single_cycle/mdu/synth/run.GMClDox2/mdu_synth.dcp`（395877 字节）。初次 20 ns 实验保留于原报告目录，125 ns 报告独立保存。8 MHz 是当前 MDU 单元的综合参考周期，完整 RV32IM Core 的取指、译码、RF 和写回路径仍须在集成后计入时钟预算。

| 运算 | 实际路径估计 | 125 ns 裕量 |
|---|---:|---:|
| [MUL](logs/budget_125ns/mul_timing.rpt) | 12.269 ns | +112.731 ns |
| [MULH](logs/budget_125ns/mulh_timing.rpt) | 13.369 ns | +111.631 ns |
| [MULHSU](logs/budget_125ns/mulhsu_timing.rpt) | 13.369 ns | +111.631 ns |
| [MULHU](logs/budget_125ns/mulhu_timing.rpt) | 13.225 ns | +111.775 ns |
| [DIV](logs/budget_125ns/div_timing.rpt) | 107.958 ns | +17.042 ns |
| [DIVU](logs/budget_125ns/divu_timing.rpt) | 102.597 ns | +22.403 ns |
| [REM](logs/budget_125ns/rem_timing.rpt) | 108.088 ns | +16.912 ns |
| [REMU](logs/budget_125ns/remu_timing.rpt) | 103.634 ns | +21.366 ns |

八种运算模式的路径报告均显示 Slack (MET)，重新综合及全部报告生成脚本退出码为 0。

- [125 ns 资源报告](logs/budget_125ns/utilization.rpt)
- [125 ns 综合日志](logs/budget_125ns/vivado_synth.txt)
- [125 ns 时序汇总](logs/budget_125ns/timing_summary.rpt)
- [125 ns 最长路径](logs/budget_125ns/combinational_timing.rpt)

## 6. 结论与后续验证

独立 MDU 的 6181 项行为自检在两种仿真器上全部通过，XC7Z020 单元综合成功，硬件共享已核对。原 20 ns MDU 除法组合路径预算未满足，125 ns 降频参考预算重新综合后通过。RV32IM 集成、完整系统时序、布局布线和板级验证仍待执行。下一步建议在用户审核后开展 RV32M Decoder 和 MDU 的 Core 集成，并基于 8 MHz 参考周期重新评估完整单周期路径。
