# datapath — Step 05 控制驱动验证

[RTL](../../../../../rtl/cores/rv32/multi_cycle/core/datapath.sv) · [自检平台](../../../../../verification/cores/multi_cycle/tb/datapath_tb.sv) · [控制包](../../../../../rtl/cores/rv32/multi_cycle/core/control_pkg.sv) · [综合脚本](../../../../../scripts/synthesis/multi_cycle/synth_datapath.tcl)

## 接口与采样

实现 Step 01 冻结的 datapath 端口。复用 program_counter、register_file、immediate_generator、alu 和 multicycle_lsu。输入 decoded 由当前 IR 译码得到，平台直接驱动 ctrl_t。PC 同步复位至 RESET_PC，x0 读零，其余 RF 内容由软件初始化。InstrPC、IR、A/B、ALUOut、MDR 和 MDUResult 只在 rst_n 且相应使能有效的上升沿捕获。每个新执行序列使用前必须先写入。

| 操作 | 必须设置的选择 | 上升沿行为 |
|---|---|---|
| 取指请求 | A_PC、B_FOUR、ADD、PC_ALU | PC 和 InstrPC 同时写入，InstrPC 保存自增前的地址 |
| 取指捕获与译码 | ir_write 和 ab_write 分拍 | IR 捕获同步读数，下一拍 A/B 捕获组合读口 |
| AUIPC / LUI | A_INSTR_PC 或 A_ZERO 加 B_IMM | 结果进 ALUOut，随后 WB_ALUOUT 写回 |
| 分支 | A_INSTR_PC 加立即数，随后 A_REG 与 B_REG 比较 | 先写 ALUOut，再保持目标。比较拍选 PC_ALUOUT。SUB 判等，SLT、SLTU 分别作有符号和无符号比较 |
| JAL / JALR | PC_ALU 或 PC_JALR_ALIGNED | JALR 先清 bit 0，bit 1 仍参与对齐检查。链接在下一拍选择 A_INSTR_PC、B_FOUR、ADD 和 WB_ALU_LINK |
| 访存 | 地址拍用 A_REG 加 B_IMM | EX_MEM 检查当前和，验证通过后才锁存 ALUOut。总线按 ALUOut 请求。读请求、mdr_write、WB_LOAD_EXTRACT 分三拍 |
| M 结果 | mdu_result_write，随后 WB_MDU_RESULT | 仅锁存外部完成值，等待期间保持 A/B。测试用注入值模拟完成 |

## 控制器接线约束

- 先选定 ALU 输入、alu_op 与 pc_src，再根据 branch_taken、target_misalign 等反馈决定是否置 pc_write。target_misalign 描述候选目标。未跳转时控制器忽略它。禁止用写许可选择待检查目标。
- 冻结端口没有 state 输入。lsu_phase 是组合选择信号，无状态寄存器。EX_MEM 保持 dmem_en、dmem_we、mdr_write 为零且选择默认 WB_ALUOUT。即使禁止 aluout_write，对齐检查仍读取当前 alu_result。后续 dmem_en 或 mdr_write 使用保存地址，dmem_we 选择写通道，WB_LOAD_EXTRACT 只在加载写回选择。控制器仅在 EX_MEM 消费 data_misalign，避免访问使能与对齐反馈互相依赖。
- Store 需 rst_n、dmem_en、dmem_we 和合法对齐译码同时成立。外层仍负责地址权限、故障及总线使能。WB_LOAD 使用原始 MDR 和 ALUOut 低位取数，寄存器写回带扩展值，提交载荷保留未扩展的字。掩码为零时对应数据和地址无效。
- 提交载荷在写入沿前采样。PC 获准改写时用选定目标，否则用当前 PC。写 x0 关闭实际写入及 retire_rd_we。Core 负责覆盖 retire_valid 和 retire_order。本模块没有提交计数器。

## 复现与覆盖

从仓库根目录执行。输出隔离在 build/multi_cycle/datapath/ 下。无需为仿真提前生成程序镜像。

~~~bash
set -e
for sim in iverilog xsim; do
    for unit in datapath control_pkg multicycle_decoder multicycle_lsu synchronous_instruction_memory synchronous_data_memory; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
done
src="$PWD/scripts/synthesis/multi_cycle/synth_datapath.tcl"
mkdir -p build/multi_cycle/datapath/synth
cd "$(mktemp -d build/multi_cycle/datapath/synth/run.XXXXXXXX)"
vivado -mode batch -source "$src"
grep -Fx 'PASS: synthesized datapath' vivado.log
test -s datapath.dcp
~~~

平台使用真实译码器、同步 ROM 和 RAM。手工控制字在上升沿间驱动，沿前检查提交载荷，沿后等待非阻塞赋值稳定再检查寄存器。自己生成允许写入的控制字，验证的边界止于 datapath。

- 逐拍核对所有禁写寄存器保持。复位地址取 0xFFFFFFFC，检查 PC 回绕、旧 PC、IR 捕获与下一拍操作数读取。后续改变外部指令字，验证缓冲值保持。通过相关读回核对真实 RF 写入、x0、复位期间禁止 RF 写和存储写。
- 覆盖四个 A 源、三个 B 源、三个 PC 源及四个写回源。六种分支各走两个方向，另测两种非对齐目标。比较 INT_MIN 和 1，区分有符号溢出和无符号顺序。覆盖负偏移 JAL、JALR 奇地址、清零后 bit 1 仍置位和 rd=rs1 的链接。
- 测试当前 ALU 和历史 ALUOut 对齐不同的场景。SW 之后执行 LB/LBU/LH/LHU/LW，捕获后切换外部读数，比较原始读字、掩码、有效地址和扩展值。另测复位抑制 SB、SH 上半字合并和实际读回。MDU 输入由测试端模拟单拍完成，随后改变外部结果并等待，再核对写回。
- 初次定向测试发现两处测试向量错误：写 x0 时 ALUOut 应保留 −1，只有有效写回被屏蔽；JAL x5,−4 应使用 0xFFDFF2EF。已分别核对计算结果与写回效果，并修正 J 型立即数字段，保留目标地址断言。

## 实测结果

Icarus Verilog 11.0 与 XSim 2024.1.1 各通过 240 个上升沿的定向控制序列，包括 14 组分支和 9 次加载任务，另有半字合并后的整字回读。两个仿真器分别通过 control_pkg、multicycle_decoder、multicycle_lsu 和同步 IMEM、DMEM 回归，共 12 次运行，退出码均为 0。逐项检查最新的编译、展开和仿真日志及完整通过标记，未发现错误或警告。日志在 build/单元名/仿真器/run.*/ 下。

Vivado 2024.1.1，xc7z020clg400-1，独立综合退出码为 0。报告目录为 build/legacy/multi_cycle/datapath/synth/run.QXTon5hd/。utilization.rpt 与 hierarchy.rpt 记录 876 个 Slice LUT，其中 48 个存储 LUT，256 个 FF、24 个 CARRY4，BRAM 与 DSP 均为零。RF 推断为分布式 RAM，八个 32 位寄存器合计 256 位。loops.rpt 中 LUTLP-1 违规为零。无错误或严重警告。

| 综合后检查 | 最差裕量 (ns) | 总负裕量 (ns) | 最差路径 |
|---|---:|---:|---|
| Setup | -1.235 | -74.035 | IR[20] → branch_taken |
| Hold | -0.812 | -361.771 | decoded.rd[1] → RF 写地址 |

**10 ns 独立时序检查未通过**。timing_summary.rpt 使用零输入、输出延迟模型，控制与译码是外部端口。最差建立路径经过立即数及共享 ALU 选择逻辑。保持路径来自外部寄存器索引。Timing 38-242 提示独立综合缺少 HD.CLK_SRC，实际时钟延迟和偏斜仍待集成。以上是综合估计，后续需要整核布线报告评估性能。未施加 false path 或 multicycle path。

vivado.log 的 Synth 8-3917 对应由上层填写的提交有效位和序号。8-7129 涉及外层使用的取指使能和 MDU 控制、立即数生成器未使用的低指令位、LSU 未使用的译码字段。8-7080 表示未达到并行综合条件。未运行物理实现、上板及整核指令回归。
