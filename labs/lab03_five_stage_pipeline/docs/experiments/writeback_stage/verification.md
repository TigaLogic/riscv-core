# writeback_stage（WB）03.8 验证记录

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/writeback/writeback_stage.sv) · [自检平台](../../../../../verification/cores/pipeline5/tb/writeback_stage_tb.sv) · [脚本](../../../../../scripts/simulation/pipeline5/run_writeback_stage.sh) · [RTL 清单](../../../../../configs/pipeline5/writeback_stage.f)

## 接口与时序

输入为 [mem_wb_t](../../../../../rtl/cores/rv32/pipeline5/core/memory/memory_pkg.sv)。直接引用 [Lab 02 control_pkg](../../../../../rtl/cores/rv32/multi_cycle/core/control_pkg.sv) 的 retire_t、fault_t 和 fault_cause_t，沿用 [RV32I 比较基线](../../verification/rv32i_baseline.md) 的字段和原因编码。测试平台将 pipeline_register 的输出接 WB，并把 WB 写口接到 decode_stage 的两个旁路端口和公共寄存器堆。

- commit_ready 表示允许接收当前令牌，后端无外部阻塞时接高。in_ready 接 MEM/WB 的 out_ready。同步低有效复位期间禁止握手和写回，上升沿清空首故障与 64 位序号。MEM/WB 同步复位，RF 保持既有普通寄存器内容。
- 仅有效、可接收且正常的指令产生 wb_fire 和 retire_valid。上升沿前采样 PC、指令、实际 next_pc、写事件、字节地址、读写掩码、原始读字和通道对齐写数据。首条 order=0，正常退休沿累加。无效期间仅序号、事件使能和掩码有比较意义。store 的写掩码记录 MEM 已执行的写，WB 不驱动 RAM。
- 仅 wb_fire 且 reg_write 且 rd 非零时 wb_reg_write 有效。非写事件的 wb_rd、wb_data 清零。例：周期 N 的 load 在 WB 受阻，ID 保持旧读值。周期 N+1 放行时同拍旁路已扩展结果，写入沿更新 RF 和 order。N+2 的 store 可连续退休，读口从 RF 获取新值。
- 有效故障到达当拍即置 stop，即使 commit_ready 为低也阻止年轻操作。接受沿只锁存故障，随后 in_ready 拉低，stop 保持到复位。后续流水控制须将 stop 用于禁止年轻请求与新指令入队，保持当前故障槽至接收。禁止将 stop 反馈到本槽的 flush 或 commit_ready，否则可能产生组合环或妨碍锁存。较早的 RAM 写沿需在 MEM 请求前另行检查。

## 故障记录

| 来源 | 原因 | fault_addr 与指令 |
|---|---|---|
| fetch_error | PC 低两位非零为 INSTR_MISALIGNED，否则 INSTR_ACCESS | PC，指令清零且无效 |
| 非法、ECALL、EBREAK | ILLEGAL_INSTR、ECALL、EBREAK | 0，指令有效 |
| target_misaligned | INSTR_MISALIGNED | next_pc，指令有效 |
| load/store 错位 | LOAD_MISALIGNED、STORE_MISALIGNED | 原始字节地址，指令有效 |
| load/store 越界 | LOAD_ACCESS、STORE_ACCESS | 原始字节地址，指令有效 |

所有情况记录原指令 PC。取指错误优先于非法编码，数据错位优先于越界。整核由前级保证故障按序到达。

## 复现与自检

从仓库根目录执行 `bash scripts/simulation/pipeline5/run_writeback_stage.sh`。验证时使用实际弹性槽、译码、寄存器堆；综合顶层只包含 WB。

- 正常序列检查 ALU、带符号字节 load、上半字 store、JAL、load 到 x0、已采用分支和 x31 写入。核对完整退休载荷，跨 4 拍 load 和 2 拍 store 背压检查无重复事件，观察写前双端旁路和写后 RF 实值。
- 逐项注入十种故障场景，每例先退休一条较老指令，保留故障载荷的写意图和访存掩码以检验最终门控。故障阻塞 3 拍，接受后再送年轻写者并检查 5 拍记录稳定。另测复位取消待写 load 和故障、重启后首条退休序号。
- 波形重点查看 in_valid、commit_ready、in_ready、wb_fire、wb_reg_write、retire、stop、fault_info 和 id.write。按上升沿分别统计正常退休、真实 RF 写使能与故障接收次数。

## 实测

最终运行目录为 build/writeback_stage/run.F4HiISJM，脚本退出码 0。首次 Icarus 编译在枚举三目赋值处要求显式类型转换，改用条件分支。XSim 在沙箱内加载快照出现 Tcl 异常。增加复位后 RF 检查时，测试平台在复位释放的同一仿真时间片过早读取组合输出，读口检查加入 1 ns 稳定时间后在沙箱外重跑完整脚本。

- iverilog.log 与 xsim.log 各记录 18 次正常退休、15 次 RF 写入、10 次故障停止。计数跨多次复位汇总，每段退休序号独立从零开始。compile.log、iverilog.log、xvlog.log、xelab.log 和 xsim.log 通过警告、错误与 PASS 检查，writeback_sim.wdb 非空。
- Vivado 2024.1.1，xc7z020clg400-1 独立综合。utilization.rpt 记录 126 LUT、166 FF、16 CARRY4、0 BRAM、0 DSP。vivado.log 显示 0 错误、0 严重警告，唯一普通警告 Synth 8-7080 为未达到并行综合条件。尚未执行布局布线、100 MHz 时序和板测。
- 03.9 接入停顿和冲刷后需检查真实年轻 store 写沿、故障前的较老操作排空以及错误路径令牌取消。跨核程序差分安排在 03.13。
