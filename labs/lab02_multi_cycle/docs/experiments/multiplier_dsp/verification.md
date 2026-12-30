# multiplier_dsp — Step 09 独立验证

[RTL](../../../../../rtl/cores/rv32/multi_cycle/core/multiplier_dsp.sv) · [自检平台](../../../../../verification/cores/multi_cycle/tb/multiplier_dsp_tb.sv) · [综合脚本](../../../../../scripts/synthesis/multi_cycle/synth_multiplier_dsp.tcl)

## 接口与逐拍行为

clk 上升沿工作，rst_n 同步低有效。空闲且 start 有效时仅接受 op[2]=0 的三位 funct3。MUL 取无符号积低字，MULH、MULHSU、MULHU 分别取有符号×有符号、有符号×无符号、无符号×无符号积的高字。a、b 和 result 各 32 位。

| 上升沿 | 沿后数据 | busy | done |
|---|---|---:|---:|
| E0 | 锁存扩展到 33 位的两个输入和高低字选择 | 1 | 0 |
| E1 | 两个高段按有符号 17 位解释，低段补零。四路 17×17 部分积各寄存 34 位 | 1 | 0 |
| E2 | 先符号扩展到 66 位，分两组计算 LL + (HL << 16) 和 (LH << 16) + (HH << 32) | 1 | 0 |
| E3 | 两个和相加，寄存 66 位积 | 1 | 0 |
| E4 | 更新 result，选择 [31:0] 或 [63:32] | 0 | 1 |

四位有效移位寄存器控制完成。复位清有效位、done 和 result，运算寄存器允许继续更新。忙时忽略请求，E4 的新请求也丢弃。E5 可采样结果并接受下一笔，结果保持至下一次完成或复位。Core 的 WAIT 捕获与写回拍数待整核集成测量。

## 复现

在仓库根目录执行，Vivado 需支持 xc7z020clg400-1。

~~~bash
set -e
bash scripts/simulation/multi_cycle/run_unit_tb.sh multiplier_dsp xsim
bash scripts/simulation/multi_cycle/run_unit_tb.sh multiplier_dsp iverilog
mkdir -p build/multi_cycle/multiplier_dsp/synth
script="$PWD/scripts/synthesis/multi_cycle/synth_multiplier_dsp.tcl"
cd "$(mktemp -d build/multi_cycle/multiplier_dsp/synth/run.XXXXXXXX)"
vivado -mode batch -source "$script"
~~~

仿真产物位于 build/multiplier_dsp/仿真器/run.*/。综合目录含 vivado.log、utilization.rpt、hierarchy.rpt、timing_summary.rpt、loops.rpt 和 multiplier_dsp.dcp。脚本在组合环违规或未推断 DSP48E1 时失败。资源数量与时序从报告单独判读。

## 功能结果

XSim 2024.1.1 与 Icarus Verilog 11.0 各通过 400 组定向、4096 组伪随机、4 次在途复位取消和 1 次恢复后最大无符号数平方。每种操作执行 10×10 组边界组合及 1024 组 xorshift32 操作数，初始种子 0x09c0ffee。边界包含零、一、全一、有符号极值、16 位分段边界、交替位。参考用完整的 64 位乘法独立取高低字。

每笔在上升沿后 1 ns 核对 busy、done 与 result。接受后改变 op、a 和 b，交替在忙时各沿插入额外请求，检查结果保持、连续重发、单拍完成、E1 至 E4 各沿复位及取消后五拍静默。另测复位与 start 同时有效及 DIV 请求过滤。

首次 Icarus 展开拒绝 task 内 return，改用循环结束条件。首次 XSim 自检在 36 ns 记录到首笔 op 为 xxx，测试驱动从整数切片改为显式三位变量后，两种仿真均通过。Icarus 另通过 control_pkg、Core、System 和 RV32I 49 个程序的 277 次提交比对。

## Vivado 2024.1.1 独立综合

器件 xc7z020clg400-1，10 ns 时钟，外部输入输出延迟均为零。首次受限环境报告本地 Tcl Store 写权限警告，重新运行的 run.YNrURDIH 完成综合，无 ERROR 或 CRITICAL WARNING。

- ll_reg、hl_reg、lh_reg、hh_reg 各对应 1 个 DSP48E1。合计 4 DSP48E1、137 LUT、201 FF、30 CARRY4、0 BRAM。LUTLP-1 为零违规。
- 建立 WNS +6.374 ns，TNS 0，最差路径从 valid_reg[1] 到 hh_reg/CEB2。保持 WHS −0.314 ns，THS −31.669 ns，472 个端点中 130 个违例，最差路径从 op[0] 到 high_q_reg/D。最差脉宽余量 +4.500 ns。
- Synth 8-3936 裁掉无输出负载的高位，8-7080 提示并行综合条件未满足。Timing 38-242 提示域外时钟缺少 HD.CLK_SRC，时钟延迟与偏斜估计受限。建立检查通过，保持检查失败。尚无布局布线和板级结果。
