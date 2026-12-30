# rv32im_multicycle_core — DMEM 高位窗口比较（D1）

**建立时间明显改善，完整时序仍未通过。** System 50 MHz 的建立余量由 −0.998 ns 变为 +0.148 ns，100 MHz 由 −9.119 ns 变为 −5.556 ns。System 50 MHz 新增一条 rst_n 输入的保持违例，余量 −0.145 ns。全部 224 个程序的提交轨迹与基线逐字节一致。未上板。

## 修改

只改 [Core](../../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 的 DMEM 范围判定，见 [core.diff](core.diff)。原来用 33 位加法和两次大小比较，现在比较地址高位，默认配置为 bit 31:15。D2–D5 均未实施，FSM、拍数、约束和实现策略不变。

该写法取代了[原计划](../timing_abc/plan.md) D1 的“上界减宽度”方案，经用户确认后实施。等价性依赖两点：

- 窗口大小为 2 的幂，基址按窗口大小对齐。此时自然对齐的 1、2、4 字节访问不会跨越窗口边界。
- 跨界访问必然错位。control_unit 先判错位，再判越界，因此首个故障原因不变。请求阶段只会收到已通过对齐检查的地址。

data_valid 内部信号在两种情况下与旧式不同：错位访问跨出窗口末端，以及 funct3[1:0]=3。前者由错位故障覆盖，后者在 ID 已判非法，两者均不影响输出。

基址未对齐或索引宽度越界时，XSim 展开和 Vivado 综合现在会报错。Icarus 11 不支持展开期 $error，仍使用原有的运行时 $fatal。

## 功能验证

XSim 2024.1.1 和 Icarus 11.0 均通过：

| 检查 | 结果 |
|---|---|
| [窗口专项自检](../../../../../../verification/cores/multi_cycle/tb/rv32im_multicycle_core_window_tb.sv) | 5 种窗口，各 54,270 项，与 33 位参考公式的故障和总线行为一致 |
| RV32IM 全量回归 | 224 个程序、127,504 次提交。轨迹、结果、镜像和覆盖文件与基线逐字节一致，逐条拍数和 CPI 7.149242 不变 |
| RV32I 回归 | 49 个程序、277 次提交 |
| 其余单元自检与公共模块 | 全部通过，见 [XSim](regression/summary_xsim.txt) 和 [Icarus](regression/summary_iverilog.txt) 汇总 |

专项自检覆盖默认窗口、结束于 2^32 的窗口、零基址、最小窗口和 2 GiB 窗口。在 Icarus 中另试三个错误版本：高位多移一位、少移一位、阶段地址选反，均被检出。基址 0x00010004 被 XSim 和 Vivado 综合拒绝。

## 布线对比

Vivado 2024.1.1，xc7z020clg400-1，流程与[基线](../timing_abc/verification.md)相同。[输入哈希](inputs.sha256)中只有 Core RTL 与基线不同，XDC 和存储镜像逐字节相同。单位 ns，每格为修改前 → 修改后。

| 顶层 | MHz | WNS | TNS | 建立违例端点 | 内部 WNS | WHS | 保持违例端点 |
|---|---:|---:|---:|---:|---:|---:|---:|
| [Core](core_50/timing.rpt) | 50 | −0.301 → +0.330 | −13.079 → 0 | 65 → 0 | +0.033 → +1.382 | −1.084 → −1.165 | 64 → 65 |
| [Core](core_100/timing.rpt) | 100 | −10.369 → −7.180 | −4288.424 → −2822.517 | 795 → 663 | −9.708 → −6.619 | −1.009 → −1.079 | 71 → 73 |
| [System](system_50/timing.rpt) | 50 | −0.998 → +0.148 | −39.980 → 0 | 91 → 0 | −0.351 → +1.577 | +0.040 → −0.145 | 0 → 1 |
| [System](system_100/timing.rpt) | 100 | −9.119 → −5.556 | −3484.740 → −2117.019 | 736 → 691 | −8.327 → −5.243 | +0.069 → +0.054 | 0 → 0 |

四组内部保持和脉宽检查均通过，布线错误为零，DRC 无 Error，仅有与基线相同的六项 Warning。

| 顶层 | MHz | 布线后 LUT | FF | CARRY4 |
|---|---:|---:|---:|---:|
| [Core](core_50/utilization.rpt) | 50 | 1678 → 1523 | 799 → 799 | 124 → 115 |
| [Core](core_100/utilization.rpt) | 100 | 1773 → 1692 | 806 → 808 | 124 → 115 |
| [System](system_50/utilization.rpt) | 50 | 1603 → 1546 | 741 → 745 | 116 → 107 |
| [System](system_100/utilization.rpt) | 100 | 1682 → 1670 | 778 → 787 | 116 → 107 |

DSP 和 BRAM 不变。

## 剩余问题

- **System 50 MHz 保持违例。** 唯一违例为 [rst_n → state_reg[2]/D](system_50/hold.rpt)。基线的最差保持路径也从 rst_n 出发，当时余量只有 +0.040 ns。OOC 约束令输入延迟为 0，而时钟到达寄存器需 0.855 ns，因此该类路径对布局敏感。板级顶层若由寄存器同步复位，路径会不同，需在板级实现中复查。本轮没有用假路径或改约束消除它。
- **Core 保持违例。** 主要来自外部读数据输入，性质与基线相同。
- **100 MHz 仍差 5.556 ns。** System 最差内部路径从 IMEM 的指令位出发，经 ALU 选择、ALU 进位链和访存故障判断，到 fault_info 的同步控制端，共 14.534 ns，其中布线占 77.1%。范围检查的进位链已不在该路径上。
- 每种配置只实现一次，差值包含布局波动。50 MHz 的建立余量仅 0.148 ns，不能视为稳健裕量。

## 复现

在仓库根目录执行，RISCV_TESTS 指向 riscv-tests 87d3bcf。原始运行目录见 [runs.tsv](runs.tsv)。

~~~bash
for sim in xsim iverilog; do
    bash scripts/simulation/multi_cycle/run_unit_tb.sh rv32im_multicycle_core_window "$sim"
    bash scripts/regression/multi_cycle/run_rv32im_regression.sh "$sim" --first 0 --seeds 100 --suite "$RISCV_TESTS"
done
bash scripts/synthesis/multi_cycle/run_step14_route.sh
~~~
