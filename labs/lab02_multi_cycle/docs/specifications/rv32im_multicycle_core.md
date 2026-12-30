# rv32im_multicycle_core — Lab 02 v1.0

Step 01 冻结基线。来源为用户提供的 Lab02_Architecture_Spec_and_RTL_Plan.md v1.0（§1–8）与已确认的 Step 00 决策。本文规定后续实现及验收语义。各模块端口声明见 [RTL 清单](../../../../configs/multi_cycle/rtl.f) 所列源码。变更先确认并更新[决策记录](../architecture/rv32im_multicycle_core.md)。

## 边界与参数

单发射、顺序、无重叠，XLEN=32，小端，固定 32 位指令，IALIGN=32。先实现 RV32I 的整数计算、控制、访存与 FENCE，再启用全部八条 M 指令。目标共 46 种正常提交指令，另有 ECALL/EBREAK 两种调试停止行为。无 CSR、异常向量、中断、压缩指令、跨字非对齐访问、缓存或总线握手。

| Core 与 System 同名参数 | 默认 | 含义 |
|---|---|---|
| RESET_PC | 0 | 同步复位地址 |
| IMEM_BASE / DMEM_BASE | 0 / 0x10000 | 32 位字节基址 |
| IMEM_ADDR_WIDTH / DMEM_ADDR_WIDTH | 13 / 13 | 本地字索引位数，各 8192 字 |
| ENABLE_M | 0 | RV32I 阶段关闭，最终 RV32IM 配置显式置 1 |
| ENABLE_BENCH_MMIO | 0 | 保留给基准测试，关闭时整个窗口访问失败 |

System 额外接受 IMEM_INIT_FILE、DMEM_INIT_FILE，默认为空字符串，分别传至两块存储器的 INIT_FILE。System 将同一组参数传至 Core 和物理地址转换逻辑，不采用两套独立配置。

[Step 07](../experiments/rv32i_integration/verification.md) 使用默认 RV32I 配置。[Step 11](../experiments/multicycle_mdu/verification.md) 接通 MDU。ENABLE_M=0 时所有 M 编码均在 ID 判非法，ENABLE_M=1 时合法 M 请求进入 START。基准 MMIO 尚未接入。

## 数据与控制边界

| 模块 | 输入 | 输出与责任 |
|---|---|---|
| [rv32im_multicycle_system](../../../../rtl/cores/rv32/multi_cycle/top/rv32im_multicycle_system.sv) | clk, rst_n | fault_info、debug_info、retire。内部连接 Core、同步 ROM/RAM 和可选响应选择器 |
| [rv32im_multicycle_core](../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) | clk, rst_n, imem_rdata[31:0], dmem_rdata[31:0] | imem_en、imem_addr[31:0]、dmem_en、dmem_addr[31:0]、dmem_wdata[31:0]、dmem_wstrb[3:0] 及上述三组观察信号 |
| [multicycle_decoder](../../../../rtl/cores/rv32/multi_cycle/core/multicycle_decoder.sv) | instr[31:0]、参数 ENABLE_M | decoded_t。legal、指令类、寄存器索引、funct3、ALU/立即数/MDU 编码。无效 M 在 ID 判非法 |
| [multicycle_lsu](../../../../rtl/cores/rv32/multi_cycle/core/multicycle_lsu.sv) | decoded、state、alu_result、aluout、b、mdr、write_allowed | 有效地址、写数据与掩码、加载值与读掩码、对齐反馈。详见[阶段约定](../experiments/multicycle_lsu/verification.md) |
| [control_unit](../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) | clk、rst_n、decoded、地址合法性、对齐、比较、MDU 状态 | state、next_state、ctrl、retire_valid、fault_event。三段式 FSM，同步状态，组合转移和输出，默认禁止全部副作用 |
| [datapath](../../../../rtl/cores/rv32/multi_cycle/core/datapath.sv) | clk、rst_n、ctrl、decoded、两路读数据、mdu_result | PC、InstrPC、IR、A/B、当前 ALU 结果、ALUOut、写通道、比较及对齐反馈、retire_data |
| [multicycle_mdu](../../../../rtl/cores/rv32/multi_cycle/core/multicycle_mdu.sv) | clk、rst_n、start、op[2:0]、a/b[31:0] | busy、done、result[31:0] |
| [synchronous_instruction_memory](../../../../rtl/common/memory/synchronous_instruction_memory.sv) | clk、en、word_addr[AW-1:0] | rdata[31:0] |
| [synchronous_data_memory](../../../../rtl/common/memory/synchronous_data_memory.sv) | 同 ROM，增加 wdata[31:0]、wstrb[3:0] | rdata[31:0]，READ_FIRST |

Core 按当前 PC 计算 fetch_valid。data_valid 在 EX_MEM 使用当前 alu_result，在 MEM_RD_REQ 和 MEM_WR 使用 aluout 复核范围。地址选择只依赖状态，禁止依赖 dmem_en。System 负责地址转换与镜像。控制器使用状态和译码选择 ALU 输入，比较与地址检查结果仅影响转移和写使能，禁止反馈至同周期操作数选择。Core 负责首次故障锁存、调试状态、提交序号和最终有效门控。datapath 提供提交载荷，Core 覆盖 retire_valid 和 retire_order。固定延迟，无 ready 或 rvalid。

## 存储与 LSU

[同步存储器验证](../experiments/memory/verification.md)。两模块的 AW 分别默认取 IMEM_ADDR_WIDTH 和 DMEM_ADDR_WIDTH，仿真接受 1–30 位本地字索引，实际容量受器件和系统地址窗口限制。INIT_FILE 为空时跳过加载。非空路径由运行目录解析，使用 $readmemh 的 32 位十六进制字格式，@ 后的索引为本地字序号。例如 @1fff 对应默认 ROM 的 0x7FFC 或 RAM 的 0x17FFC。文件必须存在，未覆盖位置不得假定为零。两块均无复位端口，首个有效请求之前的读输出无效。

- IMEM 只取指，0x00000000–0x00007FFF。DMEM 只读写数据，0x00010000–0x00017FFF。可选 MMIO 窗口 0x10000000–0x100000FF。开启后仅允许规定偏移、方向及对齐的字访问，读请求锁存响应选择，延迟与 RAM 相同，禁止双选。
- 容量为 2^(AW+2) 字节。检查自然对齐、窗口互斥及上界不超过 2^32。DMEM 基址必须按窗口大小对齐，Core 比较 bit 31:AW+2 判定范围，跨界访问必然错位并优先报错位故障。IMEM 仍以 33 位计算整个访问的范围。合法后才取 (addr−BASE)>>2 的低 AW 位。DMEM 最后合法字为 0x17FFC，0x18000 访问失败。只检查低地址位会产生别名。
- 单端口块存储器，ROM 使用 rom_style=block，RAM 使用 ram_style=block。请求上升沿采样，NBA 后输出新读数，下一上升沿 IR/MDR 捕获。无额外输出级。en=0 保持，空闲 wstrb=0。读 en=1 且 wstrb=0。写沿输出旧字，按使能逐字节更新。初始化按本地 32 位字镜像装入，未初始化内容未知。CPU reset 保留已写数据，禁止复位整个数组。
- LSU 的 funct3 与指令一致。B 左移 8×addr[1:0] 形成写数据，仅选中通道有效。字节任意偏移、掩码 0001 左移偏移量；半字地址 bit0=0、掩码 0011 或 1100；字低两位为零、掩码 1111。MDR 保存原始字，WB_LOAD 再执行 LB/LH 符号扩展、LBU/LHU 零扩展或 LW。非 MEM_WR 禁止写掩码。

## 状态、寄存器与周期

[控制器反馈、故障门控与状态路径验收](../experiments/control_unit/verification.md) · [数据通路控制字、对齐反馈与提交载荷采样](../experiments/datapath/verification.md)

状态编号与 state_t 一致。下表每行从左至右每个状态耗时一拍，动作在状态结束沿生效。所有合法指令共用 0 IF_REQ（合法取指，InstrPC←旧 PC，PC←PC+4）、1 IF_CAPTURE（IR←imem_rdata）、2 ID（普通指令 A/B←RF）。末状态提交后返回 0。故障转入 19 FAULT 并保持至复位。逻辑状态用于调试，物理编码允许自动选择。

| 类别 | ID 之后的状态与动作 | 总周期 |
|---|---|---:|
| R/I 算术逻辑 | 3 EX_ALU：A 与 B/立即数运算写 ALUOut → 13 WB_ALU 写回 | 5 |
| LUI / AUIPC | 9 EX_UPPER：零或 InstrPC 加 U 立即数写 ALUOut → 13 WB_ALU | 5 |
| Load | 4 EX_MEM：检查 A+imm 并锁存 → 10 MEM_RD_REQ：ALUOut 发读 → 11 MEM_RD_CAPTURE：MDR 捕获 → 14 WB_LOAD | 7 |
| Store | 4 EX_MEM 同上 → 12 MEM_WR：按 ALUOut 和 B 写选中通道 | 5 |
| Branch | 5 EX_BRANCH_TARGET：InstrPC+imm 写 ALUOut → 6 EX_BRANCH：比较 A/B，仅 taken 更新 PC | 5 |
| JAL / JALR | 7 EX_JAL：InstrPC+imm 或 8 EX_JALR：(A+imm) 清 bit0，写 PC → 15 WB_LINK：InstrPC+4 写回 | 5 |
| FENCE | 在 ID 提交，无 RF 或数据存储副作用 | 3 |
| M | 17 MDU_START → 18 MDU_WAIT 共 N 拍，完成时锁存 MDUResult → 16 WB_MDU | 5+N |

PC、InstrPC、IR、A、B、ALUOut、MDR、MDUResult 各 32 位，独立写使能，未写保持。仅 PC 复位为 RESET_PC，其他中间值先写后读。IR 保持至提交，A/B 在执行和等待期间稳定。RF 双异步读、单上升沿写，x0 恒零，其余寄存器由软件初始化。

共享单 ALU。源 A 为 PC、InstrPC、A 或零，源 B 为 B、立即数或 4。PC 取 ALU、ALUOut 或清 bit0 的 JALR 结果。写回取 ALUOut、Load 提取值、ALU link 或 MDUResult。分支目标与比较分拍，比较时保持 ALUOut。BEQ/BNE 用 SUB 判零，BLT/BGE 用 SLT，BLTU/BGEU 用 SLTU，按条件取反。无独立目标加法器。

支持 ADD/SUB/SLL/SLT/SLTU/XOR/SRL/SRA/OR/AND 及对应合法立即数形式（无 SUBI），六种分支、两种跳转、两种高位运算、五种加载、三种存储和普通 FENCE。移位量取低五位，验证移位立即数高位、JALR funct3=0 和 R 型 funct7。普通 FENCE 的保留字段沿用 Lab 01 策略。拒绝 FENCE.I 和未支持的扩展。译码控制仅表示意图，所有实际使能按状态产生。

## MDU 时序

一次只接受一个请求。E0 上升沿 start 且空闲且 rst_n 时锁存 A/B 和 op，op 等于 M 指令 funct3。op[2] 选择唯一执行单元。忙时忽略新请求，START 遇忙保持且不发脉冲。完成沿寄存 result，done 拉高一拍且 busy 清零，保持结果至下一次完成。CPU 在下一沿采样 done，再下一沿写回。WAIT 禁止取指和写回。

[multiplier_dsp](../../../../rtl/cores/rv32/multi_cycle/core/multiplier_dsp.sv) 使用 clk、rst_n、start、op[2:0]、a/b[31:0]，输出 busy、done、result[31:0]。同步复位取消请求并清零输出。仅接受 op[2]=0，完成沿仍拒绝新请求，下一沿可重发。[逐拍自检与综合](../experiments/multiplier_dsp/verification.md)

- MUL/MULH/MULHSU/MULHU：按操作符号扩展至 33 位，高 17 位有符号、低 16 位补零为 17 位。E1 捕获四个 17×17 部分积，E2 先符号扩展至 66 位再按 0/16/16/32 位移位并两两相加，E3 合并，E4 选低 32 或 [63:32] 并完成，E5 捕获。仅部分积使用乘法运算符。目标 10 周期。
[divider_iterative](../../../../rtl/cores/rv32/multi_cycle/core/divider_iterative.sv) 采用 clk、rst_n、start、op[2:0]、a/b[31:0] 和 busy、done、result[31:0]。同步低有效复位优先，取消运算并清零输出。空闲时接受 op[2]=1，忙时至 E33 完成沿均忽略新请求。完成后下一沿可重发，连续特殊请求可连续逐拍返回结果。[逐拍自检与综合](../experiments/divider_iterative/verification.md)

- DIV/DIVU/REM/REMU：E0 锁存符号和绝对值，Q 为被除数幅值、33 位 R 清零。E1–E32 每拍将 Q 最高位移入 R，与零扩展除数比较，够减则减并送商位 1，否则保留移入值并送 0。E33 使用最后一轮新值修正符号并完成，E34 捕获。商向零截断，余数同被除数符号。禁止组合除法和取模。目标 39 周期。
- 除零返回全 1 商和原被除数余数。有符号最小值除以 −1 返回原值和零余数。两类在 E0 寄存完成，WAIT 一拍，共 6 周期，正常提交。

## 故障与提交

同步低有效 rst_n 复位优先，回到 IF_REQ，清除故障及序号并取消 MDU。复位有效、当拍故障或停止期间禁止取指、数据请求、写掩码、寄存器写、MDU 启动及提交。首次 fault_info 锁存至复位。Core 在故障前每拍更新内部候选信息，记录故障前 fault_info 输出全零。取指失败使用当前 PC 作 fault_pc 和 fault_addr，fault_instr_valid=0。其余指令故障保存 InstrPC、IR 和相关有效地址或目标，fault_instr_valid=1。非法状态触发 INTERNAL_STATE，禁止副作用。

对齐优先于越界。仅检查实际跳转目标，JALR 清 bit0 后检查 bit1。未对齐禁止跳转、链接及提交。对齐且越界的跳转先提交，下一次取指报错。ECALL、EBREAK 分别停止，无提交。专用板测由成功签名 x31=0x600DCAFE 加预期 EBREAK 判定 PASS。

retire 在提交上升沿 NBA 前采样。retire_order 从零开始，每次正常提交加一。记录 InstrPC、IR、实际下一 PC（taken 取目标）、有效 rd 写和字节地址、原始读字、通道对齐写数据。非访存掩码清零，按有效通道比对。rd=x0 仍提交，retire_rd_we=0。调试 PC 可已提前加四。可选 64 位 cycle_count、instret_count 为内部观察计数，每运行沿和每提交分别累加，故障后冻结。指令耗时从 IF_REQ 接受到提交沿含两端计数。
