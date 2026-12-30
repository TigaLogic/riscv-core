# rv32im_multicycle_system / rv32im_multicycle_core — Lab 02 时序优化评审 A–C

**评审决定：建议批准一次只改地址窗口判断的对照实验。** 100 MHz 的 System 整体建立余量为 −9.119 ns，内部为 −8.327 ns。50 MHz 整体为 −0.998 ns，内部为 −0.351 ns。四次实现全部布通，没有一个测试频点通过完整时序。首要问题是指令相关控制穿过共享 ALU 和访存检查，再影响写入许可及故障捕获。单独修改上界比较可能有利于 50 MHz，不能据此承诺 100 MHz。

[逐条排名与 RTL 归属](critical_paths.md) · [复跑比对](reproduction.tsv) · [阶段 C 计划与回归门槛](plan.md) · [前次 Step 14 基线](../step14_baseline/verification.md)

## A. 当前设计与可比性

**验证对象。** PYNQ-Z2 的 xc7z020clg400-1，Vivado 2024.1.1。由 [rtl.f](../../../../../../configs/multi_cycle/rtl.f) 读取生产源。两个顶层显式 ENABLE_M=1，基准 MMIO 关闭。保持原有 20 状态 FSM、单发射非重叠执行、共享 ALU、固定延迟同步 IMEM/DMEM、RF 双异步读、四阶段部分积乘法、32 轮恢复除法、同步低有效复位、提交和首次故障语义。[架构](../../../architecture/rv32im_multicycle_core.md) · [规范](../../../specifications/rv32im_multicycle_core.md)

**基线如何确认。** 先查工作区和原始实现配置。Lab 02 源码未纳入 Git 跟踪，原记录缺少逐文件源码标识，因此重新从当前源码做四次独立实现。[Git HEAD](head.txt) 只定位仓库历史。可复现输入以 [SHA-256 清单](inputs.sha256) 的 RTL、脚本及汇编为准。复跑前后校验所有输入一致。两块存储镜像均与此前四组逐字节相同。[复跑比对](reproduction.tsv) 核对旧版与复跑的 XDC 字节、综合和路由校验值、综合及布线资源、时序摘要、最大/最小及内部建立前十条的起终点、级数、延迟、余量和正负违例列表，四组均吻合。校验值见 [baseline.tsv](baseline.tsv)。原始实验目录及历史报告保留。

**约束与流程。** [原始 Tcl](../../../../../../scripts/synthesis/multi_cycle/route_rv32im.tcl) 依次执行 synth_design、opt_design、place_design、phys_opt_design、route_design。Core 和 System 各自 OOC，分别从源码以 cpu_clk 20.000 ns 和 10.000 ns 约束运行。输入与输出相对该时钟延迟均为 0 ns，rst_n 同步输入，HD.CLK_SRC 为 BUFGCTRL_X0Y0。未加时序例外。图像采用 [Step 11 冒烟程序](../../../../../../software/tests/multi_cycle/step11_mdu.S)，IMEM 和 DMEM 默认各 8192×32 位，基址 0 和 0x10000。Core 边界为外部指令、数据口，System 将两块存储器纳入时序检查。两者都没有板级时钟生成、外设及提交接口的真实板上接收端。实际 100 MHz CPU 时钟、板级封装、比特流与硬件测试须在后续获批阶段验证。**Board validation: NOT RUN.**

### 时序总表

单位 ns。WNS/TNS 及 WHS/THS 取原始 route 后 timing.rpt，端点列为失败数/受检数。WPWS 为最差脉宽余量，四组 TPWS 和脉宽失败数均为零。建立、保持、脉宽中任一违例都判失败。

| 顶层 | 目标 | 周期 | WNS | TNS | 建立端点 | WHS | THS | 保持端点 | WPWS | 固定布局估算 MHz |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Core](core_50/timing.rpt) | 50 | 20 | −0.301 | −13.079 | 65/3201 | −1.084 | −66.074 | 64/3201 | +8.750 | 49.26 |
| [Core](core_100/timing.rpt) | 100 | 10 | −10.369 | −4288.424 | 795/3215 | −1.009 | −68.248 | 71/3215 | +3.750 | 49.09 |
| [System](system_50/timing.rpt) | 50 | 20 | −0.998 | −39.980 | 91/3220 | +0.040 | 0 | 0/3220 | +8.750 | 47.62 |
| [System](system_100/timing.rpt) | 100 | 10 | −9.119 | −3484.740 | 736/3305 | +0.069 | 0 | 0/3305 | +3.750 | 52.30 |

固定布局估算采用 1000 / (目标周期 − WNS)，仅外推这一版布线的单时钟建立限制。50 MHz 与 100 MHz 的布局、复制和路由不同。不能据 100 MHz 的布局外推 52.30 MHz 后宣称 50 MHz 已通过，也不能用降频解决保持违例。当前 **最高时序通过频率尚未确定**。本阶段保留已指定的两个频点。75 MHz 及自适应细扫属于获批后的 Stage E。

| 范围 | 内部 WNS | 内部建立失败 | 内部 WHS | 内部保持失败 | 判断 |
|---|---:|---:|---:|---:|---|
| [Core 50](core_50/endpoints.tsv) | +0.033 | 0 | +0.131 | 0 | 全部建立违例位于输出，全部保持违例从存储器输入发起。内部余量很小 |
| [Core 100](core_100/endpoints.tsv) | −9.708 | 647 | +0.057 | 0 | 内部建立及外部读数据保持均需处理 |
| [System 50](system_50/endpoints.tsv) | −0.351 | 23 | +0.093 | 0 | 23 个故障寄存器端点，另有 68 个提交输出端点 |
| [System 100](system_100/endpoints.tsv) | −8.327 | 631 | +0.073 | 0 | 631 个内部端点、105 个接口端点。建立违例已不限于一组故障寄存器 |

内部范围由 [检查点脚本](../../../../../../scripts/synthesis/multi_cycle/check_route_paths.tcl) 的 all_registers → all_registers 选取，含时序原语和 CE/R 等控制引脚。WNS/WHS 和失败端点数按该查询核对。TSV 合计来自单条余量累加，报告 TNS/THS 来自 Vivado 的内部精度。边界路径需要保留，单看内部只能用于定位。

### 综合与实现资源

下表每格先给综合后、再给布线后，用量分顶层独立计算。LUT 含 LUTRAM。BRAM 为 RAMB36E1，RAMB18E1 为零。项目目标每片 53200 LUT、106400 FF、220 DSP 和 140 个 BRAM Tile。

| 基线 | LUT | FF | DSP48E1 | RAMB36E1 | CARRY4 | 报告 |
|---|---:|---:|---:|---:|---:|---|
| Core 50 | 1629 → 1678 | 799 → 799 | 4 → 4 | 0 → 0 | 124 → 124 | [综合](core_50/synth_utilization.rpt) / [布线](core_50/utilization.rpt) |
| Core 100 | 1680 → 1773 | 799 → 806 | 4 → 4 | 0 → 0 | 124 → 124 | [综合](core_100/synth_utilization.rpt) / [布线](core_100/utilization.rpt) |
| System 50 | 1586 → 1603 | 726 → 741 | 4 → 4 | 14 → 14 | 116 → 116 | [综合](system_50/synth_utilization.rpt) / [布线](system_50/utilization.rpt) |
| System 100 | 1620 → 1682 | 726 → 778 | 4 → 4 | 14 → 14 | 116 → 116 | [综合](system_100/synth_utilization.rpt) / [布线](system_100/utilization.rpt) |

[层次表](system_100/hierarchy.rpt) 和 [原语属性](system_100/primitive_settings.txt) 显示乘法器占全部 4 个 DSP，除法器使用 LUT、FF 和进位逻辑。四个 DSP 的 AREG/BREG/PREG 均为 1，MREG 均为 0。DMEM 8 个 RAMB36E1，读旧字，IMEM 6 个 RAMB36E1 并有常量优化和额外逻辑。6 个 BRAM 的推断与镜像内容有关，逻辑地址空间仍是 32 KiB。未改变存储容量。System 100 MHz 的 LUT 利用率约 3.16%，FF 约 0.73%，DSP 约 1.82%，BRAM 10%。低平均利用率与局部绕线过长可同时出现。

### 覆盖范围与告警

四组均为 Routed，所有可布线网络均完成，Core 50/100 为 2255/2303，System 50/100 为 2194/2274。路由错误为零。每组单一 cpu_clk，check_timing 的十二项计数均为零，含 no_clock、no_input_delay、no_output_delay、partial_input_delay、partial_output_delay 和 unconstrained_internal_endpoints。时序摘要带 report_unconstrained。未发现非预期无约束内部路径、组合环或脉宽违例。报告和 Vivado 日志中没有 ERROR 或 CRITICAL WARNING。

- 每组 DRC 有 6 项 Warning。DSP MREG 未启用四项，独立顶层输出缺少实际负载一项，PS7 板级环境缺失一项。另见合成器裁剪未使用位、字节写使能推断与并行条件告警，见布线目录 console.log。综合位裁剪使用现有乘法输出，未通过缩窄乘法语义获得时序。
- Route 35-198 提示 OOC 没有 HD.PARTPIN_LOCS，端口局部布线估算不完整。Core 两个频点均有输入保持修复受限警告。所有整体检查保留这些边界，不用假路径消掉。System 保持正余量也不等于实际板级复位和时钟已验证。
- 每个证据子目录包含 clocks.rpt、baseline.xdc、checks.rpt、route.rpt、drc.rpt、fanout.rpt、hierarchy.rpt、timing.rpt 和违例端点清单。以 [System 100 MHz 的约束检查](system_100/checks.rpt)、[DRC](system_100/drc.rpt)、[布线](system_100/route.rpt)、[时钟](system_100/clocks.rpt) 为例。实际工具和器件分别记录在利用率报告的 Tool Version 和 Device 栏。

### 功能与性能对照基线

再次执行 XSim 的 [Step 12 全量差分](../../rv32im_regression/verification.md)，独立模型比对、整片 DMEM、取消/停止检查均通过。当前 XSim、新旧 XSim 对照和历史 Icarus 的 ELF 派生内存镜像、程序顺序、参考套件版本、逐条提交与停止轨迹、每程序结果完全一致。见 [工作负载与轨迹 SHA-256](workload.tsv) 和 [各助记符延迟次数](latency.tsv)。

| 工作负载 | 正常提交 | 提交周期合计 | CPI |
|---|---:|---:|---:|
| 78 个定向与故障程序 | 524 | 5096 | 9.725191 |
| 46 个兼容 riscv-tests 程序 | 12197 | 63181 | 5.180044 |
| 100 个随机程序，种子 0–99 | 114783 | 843280 | 7.346733 |
| 全部 224 个程序 | 127504 | 911557 | **7.149242** |

每个程序从复位后第一次 IF 请求至每条有效提交上升沿计拍，按提交总数加权。排除复位、取消前缀、停机指令本身及停机后观察窗口。按轨迹实际分组，FENCE 3 拍，普通 ALU、分支、跳转、Store 5 拍，普通除余 39 拍，除零和有符号溢出 6 拍，Load 7 拍，乘法 10 拍。此工作负载有高比例除余，不能把这一 CPI 外推为其他软件的 CPI。Step 11 的 21 条正常提交为 306 拍，单独 CPI 14.571429；它是综合用的 ROM 镜像。两种口径不混合。

Step 12 原记录还有 RV32I 模式 49 个程序、277 次提交通过，控制、译码、RF、LSU、存储器、乘除法和 MDU 握手自检通过。只复跑了本轮所需的 RV32IM 整核工作负载。未改 RTL、公共模块、Lab 01、TB、既有测试、既有实现脚本、时序约束或存储镜像。当前没有优化后的延迟、CPI、资源或上板结果。
