# decode_stage（ID）03.5 验证记录

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/decode/decode_stage.sv) · [ID/EX 载荷](../../../../../rtl/cores/rv32/pipeline5/core/decode/decode_pkg.sv) · [自检平台](../../../../../verification/cores/pipeline5/tb/decode_stage_tb.sv) · [运行脚本](../../../../../scripts/simulation/pipeline5/run_decode_stage.sh)

## 接口与时序

复用 Lab 01 的 instruction_decoder 和 decode_ctrl_pkg，以及公共 immediate_generator、register_file。RV32I 阶段将 M 编码判非法。IF/ID 提供 in_valid、in_pc、in_instr、in_error，ID/EX 接收 out_valid 和 decoded。两端共用同一传输沿，out_ready 直接决定正常工作时的 in_ready。同步低有效 rst_n 或 flush 取消 ID 传输。由外部 pipeline_register 保存载荷，WIDTH 取 $bits(decode_pkg::id_ex_t)。

| 指令 | uses_rs1 | uses_rs2 |
|---|---:|---:|
| OP、条件分支、store | 1 | 1 |
| OP-IMM、load、JALR | 1 | 0 |
| LUI、AUIPC、JAL、FENCE | 0 | 0 |
| 空槽、取消、取指错误、非法、ECALL、EBREAK | 0 | 0 |

使用位表示指令读取哪个源。即使源编号为 x0，使用位仍可置位，后续冒险比较还要排除目的 x0。未用读值置零。rd 为 x0 时取消寄存器写使能，保留 load 请求和跳转语义。取指错误优先，故障令牌随有效位传递，禁止访存、分支、跳转和寄存器写入。其他数据字段仅在对应控制有效时消费。

WB 输入 wb_fire 表示较老指令正常退休，wb_reg_write 表示写意图。两者同时有效、rst_n 有效且 wb_rd 非零时，两个端口独立比较源编号并在上升沿前选择 wb_data。该沿同时写 RF 和允许下游捕获。若 ID 受阻，下一拍可从 RF 读到已提交值。IF/ID 受阻时保持 PC、指令和错误位，ID 读值可随 WB 更新。局部 flush 允许较老 WB 写入。复位禁写，普通寄存器沿用公共实现的上电未初始化语义。

## 自检方法

从根目录运行 `bash scripts/simulation/pipeline5/run_decode_stage.sh`。脚本读取同一份 RTL 清单供 Icarus、XSim 和 Vivado 使用。每次运行写入独立 build 目录。

- 独立真值表枚举 opcode × funct3 × funct7 共 128 × 8 × 128 组，固定 rs1=x1、rs2=x2、rd=x3，检查源使用、原始字段、合法性、寄存器写意图、访存和分支使能。另测精确 ECALL、EBREAK 与 lw x0,0(x0)。
- 在时钟上升沿前检查 rs1、rs2、双源同号、store 数据、分支、立即数字段假匹配与 x0。禁写和无握手均跨写沿复查，另测 ID 阻塞、flush、复位、取指错误优先级及空槽。波形可观察 wb_fire、wb_rd、wb_data、decoded 及 RF 读口。
- 覆盖范围限于独立 ID。完整 ALU 操作、分支执行和跨级前递的流水集成检查在后续任务执行。

## 实测结果

本轮成功目录为 build/decode_stage/run.putoCNdd。首轮在沙箱内 XSim 加载快照时出现 Tcl 异常，沙箱外用相同脚本重跑，脚本退出码 0。

- Icarus 和 XSim 2024.1.1 各通过 131,072 组编码和全部定向检查。compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log 无错误或警告，decode_sim.wdb 非空。
- Vivado 2024.1.1 对 xc7z020clg400-1 做独立综合。vivado.log 和 utilization.rpt 显示 228 LUT，其中 48 用于分布式存储，RF 初始推断为 12 个 RAM32M，优化后 vivado.log 的最终网表统计为 10 个 RAM32M。0 FF、0 BRAM、0 DSP。0 错误、0 严重警告。七条 Synth 8-7129 对应立即数生成器未使用的 opcode 位 instr[6:0]，一条 Synth 8-7080 表示未达到并行综合条件。
- 资源范围包含寄存器堆和组合 ID，边界寄存器另计。尚未执行整核布局布线、100 MHz 时序或上板验证。

## 03.16 更新

译码器改用 rv32im_instruction_decoder，新增参数 ENABLE_M（默认 0）和载荷字段 mdu_en。ENABLE_M=0 时 M 编码仍为非法指令。自检对两种取值各遍历 131,072 组编码，Icarus 与 XSim 均通过，运行目录 build/decode_stage/run.zstr1L79。
