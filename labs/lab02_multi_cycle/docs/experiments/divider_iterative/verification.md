# divider_iterative — Step 10 独立验证

[RTL](../../../../../rtl/cores/rv32/multi_cycle/core/divider_iterative.sv) · [自检平台](../../../../../verification/cores/multi_cycle/tb/divider_iterative_tb.sv) · [综合脚本](../../../../../scripts/synthesis/multi_cycle/synth_divider_iterative.tcl)

## 实现与握手

复用 mdu_op_pkg 的 DIV、DIVU、REM、REMU。空闲时在上升沿接受 start 且 op[2]=1 的请求。reset 优先，rst_n 同步低有效，清除 busy、done、result 和迭代计数。复位后必须重新请求。运行中忽略外部操作码与操作数的变化，包括 E33 上的请求。

| 上升沿 | 操作 | 沿后 busy / done |
|---|---|---|
| 普通 E0 | 将被除数幅值写入 32 位 Q，除数幅值写入 D，清 33 位 R 和计数，锁存商余选择与结果符号 | 1 / 0 |
| E1 至 E32 | 将 Q 最高位移入 R，比较零扩展 D。够减则减去 D 并向 Q 移入 1，否则保留移入后的 R 并移入 0 | 1 / 0 |
| E33 | 使用 E32 已更新的 Q 和 R，选择幅值并修正符号，寄存 result | 0 / 1 |
| 特殊 E0 | 除零时商全一、余数为原被除数。有符号最小值除以 −1 时商为 0x80000000、余数为零 | 0 / 1 |

有符号商向零截断，符号取两个输入符号异或，余数符号跟随被除数。无符号模式下 0x80000000 与 0xffffffff 走完整 32 轮。完成后 result 保持至下一次完成或复位。完成的下一沿可接受新请求，连续特殊请求可逐沿完成，每个有效沿对应一笔结果。[Step 11 整核验证](../multicycle_mdu/verification.md) 实测普通路径 39 拍、特殊路径 6 拍。

## 复现

在多周期架构目录执行。每次运行创建独立目录。

~~~bash
set -e
bash scripts/simulation/multi_cycle/run_unit_tb.sh divider_iterative xsim
bash scripts/simulation/multi_cycle/run_unit_tb.sh divider_iterative iverilog
mkdir -p build/multi_cycle/divider_iterative/synth
script="$PWD/scripts/synthesis/multi_cycle/synth_divider_iterative.tcl"
cd "$(mktemp -d build/multi_cycle/divider_iterative/synth/run.XXXXXXXX)"
vivado -mode batch -source "$script"
~~~

日志与报告保存在 build/legacy/multi_cycle/divider_iterative/ 下。仿真查看 xsim/run.*/xsim.log 和 iverilog/run.*/simulation.log。综合查看 synth/run.*/ 下的 vivado.log、utilization.rpt、hierarchy.rpt、loops.rpt、timing_summary.rpt 和 divider_iterative.dcp。综合脚本检查组合环，时序结论按报告判读。

## 自检结果

XSim 2024.1.1 与 Icarus Verilog 11.0 各通过下列检查。两次运行退出码均为 0。

- 每种操作覆盖 10×10 组定向组合及 1024 组 xorshift32 随机操作数，初始种子 0x10c0ffee。定向值包括 0、±1、±3、±13、有符号上下限及最小值加一。共 4496 组，其中 4454 组 E33 完成，40 组除零和 2 组有符号溢出在 E0 完成。
- 测试平台用 64 位有符号变量表示符号扩展或零扩展后的操作数，独立计算商和余数。每个上升沿后 1 ns 检查 busy、done 与结果保持。每轮按已消费的被除数前缀直接求商余，核对内部 Q、R、计数、除数、符号和商余选择。除法和取模运算符只用于参考计算。
- 接受后改变输入，在忙时交替插入除零请求。E1、E16、E32、E33 各取消一次，每次复位后检查 35 拍静默。另检查复位与启动同拍、过滤 MUL、恢复后普通请求和紧接的除零请求。
- Icarus 复跑 multiplier_dsp、control_pkg、Core 副作用保护、System 冒烟程序均通过。RV32I 回归通过 49 个程序，核对 277 次提交、1437 个正常执行周期。

## Vivado 2024.1.1 独立综合

目标 xc7z020clg400-1，时钟 10 ns，输入输出延迟均设为 0 ns。本次综合输出在 synth/run.J29whhyw。使用 302 个 LUT、138 个 FF、37 个 CARRY4，DSP 和 BRAM 均为零，LUTLP-1 检查零违例。

| 检查 | 最差余量 | 总负余量 | 违例端点 | 最差路径 |
|---|---:|---:|---:|---|
| 建立 | +5.070 ns | 0 ns | 0 / 378 | quotient_reg[0] → result_reg[28] |
| 保持 | −0.327 ns | −26.214 ns | 100 / 378 | op[1] → select_rem_reg |
| 脉宽 | +4.500 ns | 0 ns | 0 / 138 | — |

建立最差路径数据延迟 4.923 ns，其中逻辑 2.755 ns、估算布线 2.168 ns。Synth 8-7080 提示并行综合条件未满足。Timing 38-242 提示独立综合缺少时钟源位置属性，时钟延迟与偏斜估算受限。保持检查存在违例，尚未布局布线或上板。
