# Step 02 — register_file、alu、immediate_generator

三个模块按 [rtl.f](../../../../../configs/multi_cycle/rtl.f) 引用 rtl/common 源码，沿用原始操作编码、自检平台与独立综合 Tcl。无需复制 RTL 或增加适配模块。后续数据通路连接约定及测试边界见 [register_file](../register_file/verification.md)、[alu](../alu/verification.md)、[immediate_generator](../immediate_generator/verification.md)。

## 复现

在仓库根目录运行。脚本按自身位置定位两套架构，所有仿真和综合产物写入 Lab 02 独立构建目录。XSim 使用支持启动仿真内核的宿主环境。

~~~bash
bash scripts/simulation/multi_cycle/run_reused_units.sh xsim
bash scripts/simulation/multi_cycle/run_reused_units.sh iverilog
bash scripts/simulation/multi_cycle/run_reused_units.sh synth
bash scripts/simulation/multi_cycle/run_control_pkg_tb.sh xsim
bash scripts/simulation/multi_cycle/run_control_pkg_tb.sh iverilog
~~~

## 结果

XSim 2024.1.1 和 Icarus Verilog 11.0 分别完成编译、展开和自检。按测试平台核对连续编号及最终 PASS 行，每种仿真器各通过 2853 项。两次 control_pkg 接口回归另计，均通过。五条命令退出码均为零。单元测试验证叶模块行为，跨状态操作数捕获、写使能门控和分支控制留待数据通路与控制器集成时检查。

Vivado 2024.1.1 面向 xc7z020clg400-1 分别执行独立综合，三个顶层均生成检查点，零错误、零严重警告。

| 顶层 | XSim | Icarus | Slice LUT | 其中存储 LUT | FF | BRAM | DSP | 首条最大延迟路径估计 (ns) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| register_file | 1114 | 1114 | 113 | 48 | 0 | 0 | 0 | 3.405 |
| alu | 1534 | 1534 | 420 | 0 | 0 | 0 | 0 | 5.135 |
| immediate_generator | 205 | 205 | 32 | 0 | 0 | 0 | 0 | 2.070 |

寄存器堆映射为 10 个 RAM32M 和 4 个 RAM32X1D。ALU 使用 24 个 CARRY4。立即数生成器为组合逻辑。各顶层均报告 Synth 8-7080，未达到并行综合条件。立即数生成器的 Synth 8-7129 对应 instr[6:0]，操作码由外部选择信号处理。寄存器堆的 Timing 38-493 和 38-242 对应独立时钟端口缺少时钟源和 HD.CLK_SRC 设置。

延迟摘自各 timing_summary.rpt 的首条最大延迟路径。沿用原独立综合脚本，未施加时钟周期或 I/O 预算，无法据此判断整核 Fmax。布局布线与板级测试未执行。

## 本次日志

相对 build/legacy/multi_cycle/reused_units/ 的运行目录如下。每个目录下按顶层名称分开存放。重新运行会生成新的随机目录。

- synth/run.3vDA8ngN/
- iverilog/run.xu0TOuzl/
- xsim/run.LJblolbq/

XSim 查看 xvlog.log、xelab.log、xsim.log。Icarus 查看 compile.log 和 simulation.log。综合查看 vivado.log、utilization.rpt、timing_summary.rpt。原始产物由 Git 忽略。

## 共享路径回归

三个模块与 alu_op_pkg、imm_sel_pkg 已迁入 [rtl/common](../../../../../rtl/common)，逐字节比对迁移前的 Git HEAD 一致。迁移后重跑上方五条命令，双仿真器、自检计数与控制包回归均通过，三个独立综合成功。

在 Lab 01 的独立副本中执行 run_pynq_z2_regression.sh，Icarus 与 XSim 各通过 15 组、19359 项检查。run_pynq_z2_tb.sh 使用 Icarus 时钟模型与 XSim 6.25 MHz Clocking Wizard 各通过 27 项并核对 392 行轨迹。XSim 提示 next_pc_logic_tb 的 opcode 端口未连接。原始汇总和板级日志在 build/legacy/single_cycle/shared-rtl.cD0PJqFH/ 下。

Vivado 重跑译码器、RV32I、RV32IM 独立综合。RV32I 默认无约束综合后按 10 ns 分析的 WNS 为 -9.631 ns，显式 20 ns 约束重综合为 0.369 ns。RV32IM 在 125 ns 约束下为 12.339 ns。另有译码器常量输出、未使用输入位和独立时钟源警告。上述均为综合后估计，本次未生成板级比特流或进行实板测试。
