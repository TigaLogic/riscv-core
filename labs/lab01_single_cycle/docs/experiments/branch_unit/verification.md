# 分支比较单元（Branch Unit）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现

branch_unit 接收两个 32 位寄存器操作数、Decoder 输出的 funct3 及 branch_en。组合比较器实现 BEQ、BNE、BLT、BGE、BLTU、BGEU，输出 branch_taken = branch_en && cmp_true。BLT/BGE 使用有符号比较，BLTU/BGEU 使用无符号比较。保留 funct3 输出假条件，branch_en 为零时屏蔽分支。模块输出供 next_pc_logic 使用。

- [RTL](../../../../../rtl/cores/rv32/single_cycle/core/branch_unit.sv)
- [接口规范](../../specifications/branch_unit.md)
- [Testbench](../../../../../verification/cores/single_cycle/tb/branch_unit_tb.sv)
- [Next-PC Logic 验证](../next_pc_logic/verification.md)

## 2. 功能仿真

| 命令（相对架构目录） | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_branch_tb.sh | Icarus Verilog 11.0 | 1040/1040 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_branch_xsim.sh | XSim 2024.1.1 | 1040/1040 | 0 | 0 |

两种仿真器均在 2080 ns 结束，全部自检日志逐项完全一致。

| 编号 | 内容 |
|---|---|
| 0001–0012 | 六种比较的定向测试，包含相等、不同、符号边界及无符号边界 |
| 0013–1036 | 8 个边界操作数的全部 64 组有序组合 × 8 个 funct3 × 2 个 branch_en 值 |
| 1037–1040 | X/Z funct3、禁用时的未知操作数及合法译码恢复 |

矩阵的独立参考模型通过翻转符号位将二补码顺序转换为无符号顺序，以逻辑取反计算大于等于条件。两种仿真器的编译与展开通过。初次 XSim 在受限环境下初始化失败，获得 Vivado 运行权限后重新执行成功，首次日志保留于本地构建目录。

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形

实际波形保存于下列本地路径（相对仓库根目录），可通过脚本重建。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/branch_unit/iverilog/run.CPQ3ZDFI/branch_unit_tb.vcd` | 97494 |
| WDB | `build/legacy/single_cycle/branch_unit/xsim/run.eVYK4Rnl/branch_unit_tb.wdb` | 42613 |
| WCFG | `build/legacy/single_cycle/branch_unit/xsim/run.eVYK4Rnl/branch_unit_tb.wcfg` | 1692 |

独立解析 VCD 中 1040 个采样点，与两种仿真日志及 Python 整数比较参考模型逐项核对，全部一致。采样结果见 [vcd_samples.csv](vcd_samples.csv)。

| 用例 | 比较 | rs1_data | rs2_data | branch_en | branch_taken |
|---|---|---|---|---:|---:|
| 0005 | BLT | 80000000 | 7FFFFFFF | 1 | 1 |
| 0006 | BLTU | 80000000 | 7FFFFFFF | 1 | 0 |
| 0007 | BGE | 80000000 | 7FFFFFFF | 1 | 0 |
| 0008 | BGEU | 80000000 | 7FFFFFFF | 1 | 1 |

## 4. FPGA 独立综合

Vivado 2024.1.1 使用 `bash scripts/synthesis/single_cycle/run_branch_synth.sh` 执行 branch_unit 的 out-of-context 综合，目标器件 xc7z020clg400-1，退出码 0。成功生成 checkpoint `build/legacy/single_cycle/branch_unit/synth/run.q5af3ya5/branch_unit_synth.dcp`（27147 字节）。

| 资源 | 用量 |
|---|---:|
| Slice LUTs / Logic LUTs | 72（0.14%） |
| CARRY4 | 18 |
| FF | 0 |
| Latch | 0 |
| Distributed RAM LUTs | 0 |
| BRAM | 0 |
| DSP | 0 |

综合无 error 或 critical warning，1 条 Synth 8-7080 warning 表示未满足并行综合条件。初次综合由于用户 Tcl 缓存权限出现 Common 17-741 警告，最终在 Vivado 运行权限下重新综合成功。CARRY4 用于大小比较，纯组合模块无 FF 或 Latch。

最长无约束路径从 rs2_data[4] 到 branch_taken，综合后估计 4.769 ns（逻辑 1.460 ns，估计布线 3.309 ns），经过 3 个 CARRY4 和 3 个 LUT6。独立模块无用户时序约束，实际布线后时序需在整核实现中验证。

- [综合日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [时序报告](logs/timing_summary.rpt)
- [网表属性报告](logs/design_properties.rpt)

## 5. 结论

全部 1040 项独立行为自检和 XC7Z020 独立综合通过。与 next_pc_logic 的真实译码数据通路验证记录见 [Next-PC Logic 实验](../next_pc_logic/verification.md)。
