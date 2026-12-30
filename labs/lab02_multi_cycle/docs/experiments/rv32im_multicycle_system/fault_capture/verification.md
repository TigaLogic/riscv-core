# rv32im_multicycle_core — 首次故障捕获解耦（D3）

**采纳 D3a，撤回 D3b。** D3a 之后 System 50 MHz 通过建立、保持和脉宽检查，建立余量 +1.325 ns。这是独立（OOC）布线结果，不代表板级通过。100 MHz 仍未通过，整体建立余量 −5.646 ns，内部 −4.679 ns。行为和拍数不变，未上板。

## 两轮修改

起点为 [D1](../dmem_window_check/verification.md)，提交 6333517。

| 轮次 | 单次修改 | 结论 |
|---|---|---|
| D3a | [Core](../../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 在首次故障前每拍预存候选故障信息，使能只取决于已寄存的故障标志。晚到的 fault_event 只驱动故障标志和原因的数据端。故障记录前 fault_info 输出为零。[差异](core.diff) | 采纳 |
| D3b | 在 D3a 上，control_unit 的写使能和提交只检查当前状态可能产生的故障，不再使用全局 fault_event 否决。[差异](rejected_d3b/control_unit.diff) | 撤回 |

D3a 的语义保持不变：首个故障同时捕获全部字段，停机后保持至复位，同沿副作用仍被抑制。除故障标志外，内部候选寄存器不再复位，由输出门控保证复位后 fault_info 为零。

## 功能验证

XSim 2024.1.1 和 Icarus 11.0 在 D3a 的冻结副本上运行，RTL 与当前源码逐字节一致。

| 检查 | 结果 |
|---|---|
| [与 D1 逐拍锁步对照](equivalence/lockstep_tb.sv)（XSim） | 6,000 段随机程序、92,213 拍、7,903 次提交，全部 Core 输出一致。命中 9 种可达故障原因，含随机中途复位 |
| RV32IM 全量回归 | 224 个程序、127,504 次提交。轨迹、结果、镜像和覆盖文件与基线逐字节一致 |
| RV32I 回归、14 项单元自检、公共模块 | 全部通过，见 [XSim](regression/summary_xsim.txt) 和 [Icarus](regression/summary_iverilog.txt) 汇总 |

去掉输出门控的错误版本能被锁步对照检出。D3b 也通过了同样的回归和锁步对照，另有 524,288 组[控制向量穷举](rejected_d3b/control_equiv.txt)与 D1 一致，撤回只因时序。

## 布线对比

Vivado 2024.1.1，xc7z020clg400-1，流程、XDC 和镜像不变。[输入](inputs.sha256)中只有 Core RTL 与 D1 不同。单位 ns。报告链接指向 D3a。

| 顶层 | MHz | 版本 | WNS | TNS | 建立违例 | 内部 WNS | WHS | 保持违例 | LUT | FF |
|---|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Core](core_50/timing.rpt) | 50 | D1 | +0.330 | 0 | 0 | +1.382 | −1.165 | 65 | 1523 | 799 |
| | | **D3a** | +0.307 | 0 | 0 | +1.972 | −1.164 | 65 | 1571 | 799 |
| | | D3b | +0.424 | 0 | 0 | +1.884 | −1.181 | 64 | 1593 | 799 |
| [Core](core_100/timing.rpt) | 100 | D1 | −7.180 | −2822.517 | 663 | −6.619 | −1.079 | 73 | 1692 | 808 |
| | | **D3a** | −6.709 | −1961.087 | 423 | −5.547 | −1.260 | 90 | 1751 | 825 |
| | | D3b | −8.137 | −2586.958 | 612 | −6.595 | −1.132 | 74 | 1729 | 809 |
| [System](system_50/timing.rpt) | 50 | D1 | +0.148 | 0 | 0 | +1.577 | −0.145 | 1 | 1546 | 745 |
| | | **D3a** | **+1.325** | 0 | 0 | +2.846 | **+0.054** | 0 | 1581 | 749 |
| | | D3b | +0.953 | 0 | 0 | +2.224 | −0.162 | 1 | 1404 | 741 |
| [System](system_100/timing.rpt) | 100 | D1 | −5.556 | −2117.019 | 691 | −5.243 | +0.054 | 0 | 1670 | 787 |
| | | **D3a** | −5.646 | −1768.689 | 593 | −4.679 | +0.056 | 0 | 1721 | 839 |
| | | D3b | −5.969 | −1632.373 | 460 | −4.536 | +0.043 | 0 | 1495 | 759 |

CARRY4、DSP 和 BRAM 不变。布线错误和 DRC Error 均为零。

**撤回 D3b 的理由。** System 100 MHz 的 TNS、内部余量和 LUT 有改善，但两个顶层 100 MHz 的整体 WNS 都变差，Core 变差 1.428 ns，System 50 MHz 又出现保持违例。收益不一致，按计划不保留。

## 剩余问题

- **100 MHz 的整体 WNS 基本未动。** D3a 使 System 变差 0.090 ns，内部改善 0.564 ns。最差端点是 retire 提交输出，其次是状态寄存器、提交计数器使能和 DMEM 写数据。路径从指令位出发，经 ALU 选择与访存、跳转判断到达这些端点，约八成延迟为布线。
- **DMEM 写数据路径属于 D2。** 实时 ALU 地址与已保存地址共用一次范围判断，综合后请求阶段的访存许可仍带有 ALU 组合路径。拆开两者是下一个候选，尚未实施。
- **System 50 MHz 保持余量只有 +0.054 ns，** 最差路径仍从 rst_n 输入出发，对布局敏感。需在板级同步复位下复查。
- **Core 保持违例** 仍主要来自外部存储器读数据输入。
- 每种配置只实现一次，零点几纳秒的差异可能来自布局波动。

## 复现

在仓库根目录执行。锁步脚本从 Git 提取 6333517 的参考源码。原始运行目录见 [runs.tsv](runs.tsv)，其中 a 为 D3a，ab 为 D3b。

~~~bash
bash labs/lab02_multi_cycle/docs/experiments/rv32im_multicycle_system/fault_capture/equivalence/run.sh
bash scripts/regression/multi_cycle/run_rv32im_regression.sh xsim --first 0 --seeds 100 --suite "$RISCV_TESTS"
bash scripts/regression/multi_cycle/run_rv32im_regression.sh iverilog --first 0 --seeds 100 --suite "$RISCV_TESTS"
bash scripts/synthesis/multi_cycle/run_step14_route.sh
~~~
