# rv32im_multicycle_system 与 rv32im_multicycle_core — Stage B 关键路径定位

[返回基线](verification.md) · [每条路径、等级、端点和 RTL 对照](critical_paths.md) · [待审批的方案](plan.md)

## 排名结论

全局、内部、建立、保持四类各提取 20 个端点，每端点一条最差路径，四组共 320 条记录，集合间有交叠。[逐条排名](critical_paths.md) 列出各频点前十条建立路径以及内部前十条，所有表格给出完整时钟组、要求、逻辑、布线、层数和时序余量。以下按影响范围排序。针对模块的查询互有重叠，不能把各项余量相加当成一次改动的收益。

| 优先级 | System 100 MHz 实际路径 | 最差建立余量 ns | 结论 |
|---|---|---:|---|
| 1 | [IMEM 相关寄存器 → retire_mem_wdata](system_100/setup20.rpt) | −9.119 | 前 20 条共享同一发起引脚，均止于不同的提交写数据位 |
| 2 | [同源 → 首次故障指令寄存器同步控制端](system_100/internal_setup20.rpt) | −8.327 | 内部前 20 条均命中此组。50 MHz 仍有 23 个此类端点 |
| 3 | [指令相关控制 → DMEM 写数据引脚](system_100/queries/RAMB36E1_in.rpt) | −7.861 | BRAM 输入也有同类长控制链，单独优化提交输出仍会失败 |
| 4 | [controller 状态寄存器 → 下一状态寄存器](system_100/queries/control_local.rpt) | −7.384 | 指令控制、操作数选择、地址检查、状态转移反馈，起终点都在 FSM |
| 5 | [写回到 RF](system_100/queries/rf_write.rpt)、[经分支选择到下一 PC](system_100/queries/branch.rpt)、[计数器控制端](system_100/queries/counter.rpt) | −6.993 / −6.709 / −5.905 | 目标不同，部分共用故障许可链，检查这些目标能防止路径迁移 |
| 6 | [已存地址 → 提交写数据](system_100/queries/saved_to_store.rpt)、[已存地址 → 数据 RAM](system_100/queries/aluout_to_ram.rpt) | −2.807 / −1.651 | 以 ALUOut 为源仍有字节通道、对齐和窗口复查的成本 |

### 全局第一名与内部第一名如何形成

System 100 MHz 的全局第 1 条由 IMEM 层级下对指令相关逻辑复制的发起单元出发，经 debug_instr 的综合别名、控制器 LUT、共享 ALU 进位链、访存相关进位和比较、状态相关访问授权、字节写掩码及写数据门控，到 retire_mem_wdata[26]。原始路径记录了 27 级组合逻辑、11 个 CARRY4，数据延迟 17.417 ns，其中逻辑 4.799 ns、走线 12.618 ns。走线约占 72.4%。OOC 输出时钟偏斜为 −1.666 ns，时钟不确定性 0.035 ns。连同边界假设，单拍要求为 10 ns，最终余量 −9.119 ns。

内部第 1 条源相同，终点为 core/fault_info_reg[fault_instr][31]/R。数据延迟 17.667 ns，逻辑 4.799 ns、走线 12.868 ns，27 级，11 个 CARRY4。偏斜 −0.101 ns，不确定性 0.035 ns。19 ns 量级的外部需求和 18 ns 量级的内部需求都明显超过 10 ns。仅调整端口模型不能解决寄存器控制端失败。

50 MHz 的 System 从 IMEM RAMB36E1 读端发起，内部第 1 条到 fault_instr[2]/R，数据延迟 19.597 ns，逻辑 5.486 ns、走线 14.111 ns，28 级。100 MHz 的布局下出现物理复制，起点变化，故障控制终点和访存授权问题仍存在。Core 使用外部存储器，最差发起点是 IR。两个 Core 全局前 20 名各有 10 条到 dmem_wdata 和 10 条到 retire_mem_wdata。System 两个频率的前 20 条都到 retire_mem_wdata。四组的内部前 20 条全部到 fault_instr 的同步控制端，含 Core 50 MHz 的正余量路径。

**端点分布。** [System 100 全部失败端点](system_100/max_violations.tsv) 按一个端点的一条最差路径统计，626 条从同一 IMEM 指令副本出发，110 条从状态寄存器出发。故障记录 128、提交端口 105、PC 86、提交序号 64、ALUOut 42 等。按此计数选取优化对象，避免把相似的多条总线位当成彼此独立的 20 个根因。50 MHz 的 [91 条](system_50/max_violations.tsv) 均从同一个 IMEM BRAM 出发。

### RTL 对照与因果证据

1. [译码](../../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_decoder.sv) 在整个指令期间读取 instr。IR 驱动的指令分类、立即数选择、funct3、ALU 控制和 [FSM](../../../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) 的状态选择共同决定源操作数。[datapath.sv](../../../../../../rtl/cores/rv32/multi_cycle/core/datapath.sv) 在 A、PC、InstrPC、零以及 B、立即数、4 之间选择，然后进入 [共享 ALU](../../../../../../rtl/common/alu/alu.sv)。网表显示 ctrl、共享 ALU 与多段 CARRY4。ALU 与窗口检查之间没有切断 EX_MEM 计算的额外寄存器。
2. [Core](../../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 在 EX_MEM 使用实时结果，其余状态使用已存 ALUOut。按宽度计算 33 位窗口末端再比较。System 100 MHz 穿过 data_valid 的最差路径余量 −8.836 ns。[从已存地址到 RAM 数据端](system_100/queries/aluout_to_ram.rpt) 的路径仍有 9 个 CARRY4、18 级逻辑。有效地址形成与窗口/字节选通是连续的两段工作，必须分开测。
3. [控制单元](../../../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) 既在 EX_MEM 检查访问，又在 MEM_RD_REQ/MEM_WR 对 ALUOut 重查。fault_event 抑制通用写入并影响状态转移。dmem_en 和 dmem_we 对保存地址授权，不应直接改接完整 fault_event。[数据通路](../../../../../../rtl/cores/rv32/multi_cycle/core/datapath.sv) 用访存授权选择 LSU 阶段，[LSU](../../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_lsu.sv) 用合法写掩码门控数据。在共享逻辑优化后，部分路径从实时 ALU 经阶段选择、许可再到掩码。STA 看到跨不同状态的选择支路，不能仅根据 FSM 多周期就排除这些物理路径。
4. [Core 首故障处理](../../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 要在同沿保存 InstrPC、故障指令、有效位、地址和原因。捕获条件依赖首次故障判定。报告的 /R 是同步控制引脚，不能等同于异步复位网或视为可豁免的调试输出。System 的内部最差路径穿过 data_valid 相关控制到达 /R。全局第一名的末端是写数据的屏蔽选择，不能把其全部 11 个进位单元归给一个比较器。
5. [物理扇出](system_100/fanout.rpt) 中乘法器同步控制网为 292，指令相关网最高 117，ALU B 操作数相关网约 99。全局时钟使用专用时钟资源，不能将其与普通扇出混评。50 MHz 的首路径同样以布线为主。未发现组合环或未完成路由。没有拥塞数据支持“全片资源耗尽”的结论，局部扩散和反复跨层级才是值得对照的候选。

## 15 类瓶颈逐项筛查

下表余量单位 ns，主要取 System 100 MHz。查询按有明确对象的最差整条路径报告，并非模块内独立固有延迟。对象过滤、计数及实际起终点见 [命名探针](system_100/probes.tsv) 和 [指定起终点](system_100/cones.tsv)。NA 表示该层级或命名不存在，不能当作通过。跨层网的综合名称可能来自其消费者，引用范围以起点、终点及展开的 LUT、进位链和 RTL 共同判定。

| 项 | 证据 | 结论和对应模块 |
|---|---|---|
| 1. ALU 操作数选择 | [经过 alu_a](system_100/queries/alu_a.rpt) −9.114，[经 alu_b](system_100/queries/alu_b.rpt) −8.701；[A → ALUOut/D](system_100/queries/a_to_alu.rpt) +1.731，[B → ALUOut/D](system_100/queries/b_to_alu.rpt) +1.110 | 控制和结果使用范围比寄存操作数到数据端的链更紧。优先分析 mux 的选择源 |
| 2. ALU 结果选择 | [alu_op](system_100/queries/alu_op.rpt) −6.704，[ALUOut 捕获](system_100/queries/aluout_capture.rpt) −6.629 到 CE | 译码、共享运算选择和故障许可交织。不能将 CE 路径解释为单纯的结果数据 mux |
| 3. 可变移位 | [B[4:0] → ALUOut 高半字](system_100/queries/shift_candidates.rpt) +1.727，6 层 LUT | 检查覆盖移位量输入相关数据锥。综合后没有可唯一定位的命名移位网；通用 shift 搜索实际命中除法器，未把它当桶形移位器。没有证据支持优先改共用 ALU |
| 4. RF | [RF → A/B](system_100/queries/rf_to_ab.rpt) +6.604，[RF 写入口](system_100/queries/rf_write.rpt) −6.993 | 共用 RF 的读取路径有余量，写入口的源是 IMEM 相关控制，不能归咎于双读口 |
| 5. 译码与状态机 | [译码](system_100/queries/decode.rpt) −8.271，[状态反馈](system_100/queries/control_local.rpt) −7.384，24 级、10 CARRY4 | 状态选择驱动 ALU 和访问判断，再反馈到状态寄存器。后者穿过 data_valid，不能只改状态编码 |
| 6. 分支与 PC | [条件](system_100/queries/branch.rpt) −6.709，[B → PC/CE](system_100/queries/b_to_pc.rpt) −3.048，[A/B → PC/D](system_100/queries/operands_to_pc.rpt) +0.705，[保存跳转目标 → PC/D](system_100/queries/saved_to_pc.rpt) +6.410 | 优先区分条件使能、对齐、比较结果与目标数据。控制比单纯的保存目标传递更紧 |
| 7. 迭代除法 | [单元内反馈](system_100/queries/div_local.rpt) +2.802，[数据引脚](system_100/queries/div_data.rpt) +3.917，[全部入口含使能](system_100/queries/div_feedback.rpt) −0.677 | 外部启动控制影响选择/使能。32 轮迭代不是 32 周期的 STA 例外，每轮均须单拍通过 |
| 8. 比较和减法 | [上界](system_100/queries/range.rpt) −8.836，[对齐相关](system_100/queries/align.rpt) −8.900 | 当前 EX 先求和再求访问末端，后续请求又使用已存地址。除法器存在比较和条件减法，但本地反馈通过，先处理访存链 |
| 9. 部分积求和 | [乘法内部](system_100/queries/mul_local.rpt) +2.726，[DSP 出口](system_100/queries/DSP48E1_out.rpt) +6.410 | 现有部分积与两级加和有寄存边界。含乘法寄存器的最差内部样本可能走控制使能，不能视为加法器自身延迟 |
| 10. DSP 寄存器 | [操作数到 DSP 数据端](system_100/queries/mul_data.rpt) +4.760，[包括 CE 在内的入口](system_100/queries/DSP48E1_in.rpt) +0.179 | 即使 MREG=0 有 DRC 提示，4 个 DSP 的最差输入样本在该次实现仍通过。增加一拍会违反 E4 固定完成 |
| 11. LSU | [保存地址到提交](system_100/queries/saved_to_store.rpt) −2.807、[到 DMEM](system_100/queries/aluout_to_ram.rpt) −1.651 | 范围、对齐、写权限、掩码和数据门控需分段定位。仅给 retire 输出加寄存会改变冻结采样协议 |
| 12. BRAM | [BRAM 输入](system_100/queries/RAMB36E1_in.rpt) −7.861，[DMEM 发起到内部](system_100/queries/dmem_data.rpt) +3.507 | IMEM 指令相关逻辑是关键源，DMEM 的写入受许可拖累。直接的 DMEM 同步读出反馈有正余量。容量、字节使能和同步保持行为必须保留 |
| 13. 高扇出与复位 | [高扇出](system_100/fanout.rpt)；[最差保持](system_100/hold20.rpt) rst_n → state[2]，+0.069 | 高扇出网与最差路径并不一一对应。仅在路径上实测长线且仍有违例时考虑物理复制。复位相关命名也可能来自同步控制复用 |
| 14. 计数进位 | [order 本地数据](system_100/queries/order_data.rpt) +6.390，[整个计数入口](system_100/queries/counter.rpt) −5.905 到 CE | 64 位序号加一并非主要失败点，长的是允许提交的控制链。基准扩展计数器未启用 |
| 15. 组合与布线 | [关键网与物理位置](system_100/internal_setup20.rpt)；[布线状态](system_100/route.rpt) | 内部首路径布线占约 73%，Core 首路径约 78%。高扇出控制与长进位、多个许可合并共同拉长时延，无法仅由布线占比推断必须换器件或插流水 |

## 保持路径与时钟

Core 的最差保持路径为外部指令/数据输入至 IR/MDR，0 逻辑级；两个频点的前 20 条均为边界数据。独立核的实际存储器在设计边界以外，输入零延迟且 OOC 未固定收发位置，源端没有 System 内的同步存储器发射时钟与实际偏差。Core 50 MHz 内部最差保持由除余返回到结果保持寄存器，100 MHz 由乘法中间寄存器到合并结果，分别 +0.131、+0.057 ns。

System 最差保持路径均从 rst_n 到控制器，时钟为 cpu_clk 同沿，要求 0 ns。100 MHz 内部最差在故障指令寄存器物理副本到 RF 分布式 RAM 的写地址；50 MHz 在 order_q 位间。实际路径和工艺角见各组 hold20.rpt 及 internal_hold.tsv。保持通过不抵消建立失败。

## 分析结论的边界

定时图允许所有未设置例外的组合弧，状态相斥可能使其中一部分不对应某一条实际执行的指令。特别是 EX_MEM 检查当拍 ALU，MEM_WR 使用 ALUOut。图中出现一条跨两种选择的长路径，说明这两个条件在网表的共享控制锥里有物理连接。它不证明处理器在一拍内真的执行了两条状态路径。先用等价的结构性分离消除不必要的依赖，不引入例外来掩盖未证明的不可达性。
