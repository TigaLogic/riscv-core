# rv32im_multicycle_core 与 rv32im_multicycle_system — 50 / 100 MHz 布线基线

提前执行 Step 14 的两个指定频点。四个设计均完成布线，四个设计的时序均未收敛。**System 在 50 MHz 仍有 23 个内部建立违例端点**。即使排除所有外部接口，最差余量仍为 −0.351 ns。RTL、指令周期和存储器配置沿用 Step 11。

## 测试方法

- Vivado 2024.1.1，目标 xc7z020clg400-1。Core 独立引出 IMEM/DMEM 接口，System 包含两块 32 KiB 同步存储器。两者均开启 ENABLE_M，基准 MMIO 关闭。两个 System 使用相同的 [Step 11 镜像](../../../../../../software/tests/multi_cycle/step11_mdu.S)，镜像中大部分 ROM 字为零，综合可折叠常量。
- 各组从 [rtl.f](../../../../../../configs/multi_cycle/rtl.f) 独立运行 OOC 综合、opt_design、place_design、phys_opt_design 和 route_design，物理优化使用默认策略。运行时分别读取 20.000 和 10.000 ns 时钟约束。四组各自布局布线，未在同一个检查点上直接改时钟。
- 每组一个 clk，指定 OOC 全局时钟起点 HD.CLK_SRC。沿用 Step 11 的外部输入与输出延迟 0 ns，rst_n 作为同步输入一起检查。未设置 false path、multicycle path，也未改 FSM 或增加流水级。
- 原始时序取自 route_design 后的 report_timing_summary。另用 [检查脚本](../../../../../../scripts/synthesis/multi_cycle/check_route_paths.tcl) 重新打开四份已布线 DCP，并用 all_registers 同时限定路径两端，单列寄存器、DSP 和 BRAM 等内部时序单元间的最差值。每个违例端点取一个最差路径。总余量的正式值取原始报告，逐条累加已显示的余量有轻微舍入差。

## 布线后时序

单位为 ns。表内 WNS、TNS 是建立检查的最差余量和总负余量，WHS、THS 是保持检查的最差余量和总负余量。WPWS 为最差脉宽余量。原始报告附各路径的时钟偏差、时钟不确定性及逐级延迟。

| 顶层 | MHz | WNS | TNS | 建立违例端点 | WHS | THS | 保持违例端点 | WPWS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [Core](rv32im_multicycle_core_50MHz/timing.rpt) | 50 | −0.301 | −13.079 | 65 | −1.084 | −66.074 | 64 | +8.750 |
| [Core](rv32im_multicycle_core_100MHz/timing.rpt) | 100 | −10.369 | −4288.424 | 795 | −1.009 | −68.248 | 71 | +3.750 |
| [System](rv32im_multicycle_system_50MHz/timing.rpt) | 50 | −0.998 | −39.980 | 91 | +0.040 | 0 | 0 | +8.750 |
| [System](rv32im_multicycle_system_100MHz/timing.rpt) | 100 | −9.119 | −3484.740 | 736 | +0.069 | 0 | 0 | +3.750 |

| 内部路径 | MHz | 最差建立 | 建立违例端点 | 最差保持 | 保持违例端点 |
|---|---:|---:|---:|---:|---:|
| [Core](rv32im_multicycle_core_50MHz/endpoints.tsv) | 50 | +0.033 | 0 | +0.131 | 0 |
| [Core](rv32im_multicycle_core_100MHz/endpoints.tsv) | 100 | −9.708 | 647 | +0.057 | 0 |
| [System](rv32im_multicycle_system_50MHz/endpoints.tsv) | 50 | −0.351 | 23 | +0.093 | 0 |
| [System](rv32im_multicycle_system_100MHz/endpoints.tsv) | 100 | −8.327 | 631 | +0.073 | 0 |

四组均无脉宽违例。Vivado 的 check_timing 十二项计数均为零，包括未时钟驱动、未约束的内部端点、缺输入或输出延迟、部分延迟约束和组合环。所有可布线网络均完成布线，布线错误为零。四组均无 DRC Error 或 Critical Warning。表中的目标频率是约束频率。当前两个测试点均不能作为时序通过频率，未测最高频率和板上稳定频率。

## 关键路径与处理顺序

**先分析 System 的 50 MHz 内部路径。** [91 个建立违例端点](rv32im_multicycle_system_50MHz/max_violations.tsv) 中 68 个位于 retire 输出，23 个位于 fault_info 寄存器。全部从同一个 IMEM BRAM 实例出发。最差整体路径到 retire_mem_wdata[8]，数据延迟 19.172 ns，源时钟延迟 1.790 ns，输出延迟 0，时钟不确定性 0.035 ns。按报告舍入，预算缺口约 0.998 ns。

[最差内部路径](rv32im_multicycle_system_50MHz/internal.rpt) 从 imem/rdata_reg_2/CLKARDCLK 经指令相关控制、共享 ALU 进位链、访存合法性及故障控制，到 core/fault_info_reg[fault_instr][2]/R。末端是故障指令寄存器的同步控制引脚。28 级逻辑，含 9 个 CARRY4。数据路径共 19.597 ns，逻辑 5.486 ns，布线 14.111 ns，布线占 72.0%。时钟偏斜 −0.194 ns，不确定性 0.035 ns。在该布局下，数据延迟加时钟开销超过 20 ns。原始输出路径及这条内部路径都经过地址检查和副作用控制相关逻辑。

| 顶层 | MHz | 全局最差建立路径 | 逻辑 / 布线延迟（ns） | 逻辑级数 |
|---|---:|---|---|---:|
| Core | 50 | IR[0] → dmem_wdata[9] | 3.741 / 14.790 | 22 |
| Core | 100 | IR[1] 副本 → dmem_wdata[0] | 4.068 / 14.614 | 24 |
| System | 50 | IMEM 读端 → retire_mem_wdata[8] | 5.486 / 13.686 | 28 |
| System | 100 | IMEM 内的指令位副本 → retire_mem_wdata[26] | 4.799 / 12.618 | 27 |

100 MHz 下 System 的最差内部路径同样结束在故障指令寄存器控制端，余量 −8.327 ns。631 个内部建立违例端点还涉及 PC、ALUOut、操作数寄存器和提交计数器。单独修改调试输出无法覆盖这些端点。两个频点的物理优化与放置结果不同，用一条路径倒推的频率只适用于那个布局。

Core 50 MHz 的 65 个建立违例全部落在输出端口，33 个 retire、32 个 dmem_wdata。Core 的 64 个和 71 个保持违例分别来自 50 和 100 MHz 的外部存储器读数据输入。两个频点的内部保持余量都为正。System 的全局最差保持路径均由 rst_n 到状态寄存器。外部接口未固定分区引脚，Route 35-198 提示这类边界路径的局部布线与时序估算不完整，板级封装需要实际时钟与接收寄存器重新验证。

后续建议先用同一个 50 MHz 镜像检查 IR 译码如何经过 ALU 和当拍访存判定影响故障信息及写掩码。优先评估缩短控制组合链、局部化高扇出信号，并保留访问范围、对齐、故障抑制与逐拍提交语义。不能根据状态名称直接把路径声明成多周期或假路径。是否调整 RTL、改变时序或进一步扫描频率需另行确认。

## 资源与检查

| 顶层 | MHz | Slice LUT | Slice FF | CARRY4 | DSP48E1 | RAMB36E1 |
|---|---:|---:|---:|---:|---:|---:|
| [Core](rv32im_multicycle_core_50MHz/utilization.rpt) | 50 | 1678 | 799 | 124 | 4 | 0 |
| [Core](rv32im_multicycle_core_100MHz/utilization.rpt) | 100 | 1773 | 806 | 124 | 4 | 0 |
| [System](rv32im_multicycle_system_50MHz/utilization.rpt) | 50 | 1603 | 741 | 116 | 4 | 14 |
| [System](rv32im_multicycle_system_100MHz/utilization.rpt) | 100 | 1682 | 778 | 116 | 4 | 14 |

两个 System 的层次报告均显示 IMEM 6 个、DMEM 8 个 RAMB36E1。4 个 DSP48E1 均属于乘法器，除法器使用 0 个。两种顶层分别优化，不应相加。各组[高扇出报告](rv32im_multicycle_system_50MHz/fanout.rpt)中乘法器的同步控制网扇出为 275 至 292，System 50 MHz 下指令相关网扇出最高 117。需结合负余量路径判断优化优先级。

四份 DRC 各有六项 Warning。DPOP-2 共四项，提示乘法器 DSP 的 MREG 可进一步流水化；RTSTAT-10 来自独立顶层没有内部负载的输出；ZPS7-1 提示缺少板级 PS7 封装。Core 有外部输入保持修复受限的布线警告。综合另提示部分积裁剪、未使用端口和 DMEM 字节写映射。实际验收仍要求完整板级设计的时序和 DRC 通过。

## 复现与证据目录

使用项目现有 Vivado 及 RISC-V GNU Binutils，在仓库根目录执行。默认执行两个顶层和两个频点，也可指定单一组合。每个目标在独立进程中综合和实现，脚本用新建目录隔离每次运行。脚本完成表示生成了报告；请按每组打印的 Timing 结论检查时序。

~~~bash
bash scripts/synthesis/multi_cycle/run_step14_route.sh
# 仅重跑 System 50 MHz
bash scripts/synthesis/multi_cycle/run_step14_route.sh system 50
~~~

[运行脚本](../../../../../../scripts/synthesis/multi_cycle/run_step14_route.sh) · [Vivado 流程](../../../../../../scripts/synthesis/multi_cycle/route_rv32im.tcl) · [检查点复核](../../../../../../scripts/synthesis/multi_cycle/check_route_paths.tcl)

每组报告的目录名由完整模块名和频率组成。归档逐字节复制自 build/legacy/multi_cycle/step14_route/ 下对应的运行目录，原始检查点 routed.dcp、baseline.xdc、Vivado 日志和完整 setup/hold 路径继续保存在本地构建目录。每个目录的 timing.rpt、checks.rpt、route.rpt、drc.rpt、fanout.rpt、hierarchy.rpt、utilization.rpt 与 endpoints.tsv 分别用于时序、约束、布线、规则、扇出、层次、资源与路径分类。System 50 MHz 另附 internal.rpt 和 max_violations.tsv。重新打开四份检查点副本，重复统计的最差余量与违例端点数一致。

| 模块 | 约束 | build/legacy/multi_cycle/step14_route 下的原始运行目录 |
|---|---|---|
| rv32im_multicycle_system | 100MHz | run.6G9a40NG |
| rv32im_multicycle_core | 100MHz | run.99QtPdw6 |
| rv32im_multicycle_system | 50MHz | run.EYdUt8oz |
| rv32im_multicycle_core | 50MHz | run.Vb8m4bTP |

基线 Git HEAD 为 fe5c054a1ca7356f810dc48e2089f80a174f7601。Lab 02 来自当前未提交的工作区，单独检出该 HEAD 无法恢复本次源码。原始路径来自当前工作区的检查点。归档目录只包含精选报告，未提交 DCP 或构建目录。

本次只提前执行 50/100 MHz 检查。Step 13 波形与性能、其余频点扫描、时序优化、比特流和上板不在本轮范围。
