# Step 03 — Decoder & LSU 验证记录

从仓库根目录执行。源码清单 [rtl.f](../../../../../configs/multi_cycle/rtl.f) 先编译编码包，然后按依赖顺序读取 Lab 01 译码和 LSU 及 Lab 02 适配层。控制包回归已将临时译码声明替换为真实模块。保留 Step 01 的脚本入口，三个自检共用 [run_unit_tb.sh](../../../../../scripts/simulation/multi_cycle/run_unit_tb.sh)。

~~~bash
for sim in iverilog xsim; do
    bash scripts/simulation/multi_cycle/run_control_pkg_tb.sh "$sim"
    bash scripts/simulation/multi_cycle/run_unit_tb.sh multicycle_decoder "$sim"
    bash scripts/simulation/multi_cycle/run_unit_tb.sh multicycle_lsu "$sim"
done
mkdir -p build/multi_cycle/decode_lsu/synth
script="$PWD/scripts/synthesis/multi_cycle/synth_decode_lsu.tcl"
cd "$(mktemp -d build/multi_cycle/decode_lsu/synth/run.XXXXXXXX)"
vivado -mode batch -source "$script"
~~~

## 仿真

| 自检 | Icarus 11.0 | XSim 2024.1.1 |
|---|---|---|
| control_pkg_tb | PASS | PASS |
| [multicycle_decoder_tb](../multicycle_decoder/verification.md) | 135172/135172 | 135172/135172 |
| [multicycle_lsu_tb](../multicycle_lsu/verification.md) | 898/898 | 898/898 |

六次运行通过编译、展开与自检，无仿真警告或错误。脚本检查阶段返回码和完整 PASS 行。译码向量每条同时校验两种配置，只计一次。输出位于 build/模块名/仿真器/run.*/ 下，Icarus 使用 compile.log、simulation.log，XSim 使用 xvlog.log、xelab.log、xsim.log。

## 独立综合

Vivado 2024.1.1，xc7z020clg400-1。[Tcl](../../../../../scripts/synthesis/multi_cycle/synth_decode_lsu.tcl) 用独立内存工程分别综合三个配置。检查 ENABLE_M 的两种实际参数绑定及三个完成标记。结果来自本次 build/legacy/multi_cycle/decode_lsu/synth/run.bpvNUlN7/ 中的 vivado.log、各顶层的 *_utilization.rpt 与 *_paths.rpt。

| 配置 | Slice LUT | 最大输入至输出路径估计 (ns) |
|---|---:|---:|
| rv32i_decoder | 49 | 4.947 |
| rv32im_decoder | 54 | 4.960 |
| lsu | 143 | 4.840 |

三组均为组合逻辑，寄存器、BRAM、DSP 用量均为零。零错误、零严重警告。Synth 8-3917 对应关闭 M 时 mdu_op 固定为零，8-7129 对应 LSU 未使用的 decoded 字段，8-7080 表示模块规模未达到并行综合条件。无 I/O 时序预算，表中数值为综合后估计。布局布线、整核性能及板级验证留待后续阶段。
