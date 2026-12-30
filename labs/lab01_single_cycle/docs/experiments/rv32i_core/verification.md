# RV32I 单周期 Core 集成实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. 实现

独立 rv32i_core 与原有 instruction_memory、data_memory 通过 v0.1 Harvard 接口连接，由 rv32i_system_top 实例化。Core 直接复用 program_counter、instruction_decoder、register_file、immediate_generator、alu、branch_unit、next_pc_logic 和 load_store_unit。使用单一 PC+4，加上 ALU 操作数及写回选择器实现完整 RV32I 数据通路。原顺序 instruction_fetch 集成模块继续作为已验证的顺序取指子集。

core_status_pkg 定义停止原因编码及优先级（当前 PC 对齐、取指访问、非法指令、实际跳转目标对齐、Load/Store 对齐、Load/Store 范围、ECALL、EBREAK）。统一执行门控限定 pc_en、rf_we、dmem_ren、dmem_wen。状态在上升沿锁存且保持至复位。成功指令的有效位、PC、指令字、下一 PC、实际寄存器写入、目的寄存器及写回值在提交边沿寄存。异常或停止指令保持 PC，禁止写入 RF/DMEM，commit_valid 为零。

- [Core RTL](../../../../../rtl/cores/rv32/single_cycle/core/rv32i_core.sv)
- [系统顶层 RTL](../../../../../rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv)
- [状态编码](../../../../../rtl/cores/rv32/single_cycle/core/core_status_pkg.sv)
- [设计规范](../../specifications/rv32i_core.md)
- [实际集成架构及图](../../architecture/rv32i_core_integration.md)
- [系统自检式 Testbench](../../../../../verification/cores/single_cycle/tb/rv32i_system_top_tb.sv)

此前所有已验证模块 RTL 和接口保持原样。当前仅执行 RV32I，RV32M 和 CSR 指令由 Decoder 拒绝。

## 2. 已验证模块回归

执行 `bash scripts/regression/single_cycle/run_rv32i_regression.sh`，在独立的 `build/legacy/single_cycle/rv32i_core/regression/run.boOzAu7G/` 目录复制已有 RTL、测试和脚本，避免覆盖历史验证证据。全部 22 次脚本运行退出码为 0。每个历史脚本检查全部预期 PASS 标记及波形文件，原始回归日志保留于此构建目录。

| 模块 | Icarus Verilog 11.0 | XSim 2024.1.1 |
|---|---:|---:|
| Instruction Memory | 40/40 | 40/40 |
| Program Counter | 33/33 | 33/33 |
| Instruction Fetch Integration | 314/314 | 314/314 |
| Register File | 1114/1114 | 1114/1114 |
| Immediate Generator | 205/205 | 205/205 |
| ALU | 1534/1534 | 1534/1534 |
| Instruction Decoder | 2318/2318 | 2318/2318 |
| Branch Unit | 1040/1040 | 1040/1040 |
| Next-PC Logic | 45/45 | 45/45 |
| Data Memory | 2753/2753 | 2753/2753 |
| Load/Store Unit | 950/950 | 950/950 |
| 每种仿真器合计 | 10346/10346 | 10346/10346 |

Icarus 另正确拒绝 3 项 IMEM 及 4 项 DMEM 非法静态参数配置。见 [实际回归摘要](logs/regression_summary.txt)。

## 3. 完整 CPU 自检

| 命令（相对仓库根目录） | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_rv32i_tb.sh | Icarus Verilog 11.0 | 232/232 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_rv32i_xsim.sh | Vivado XSim 2024.1.1 | 232/232 | 0 | 0 |

仿真于 696 ns 结束，232 条 PASS 日志逐项一致。初次 XSim 运行时生成实例的波形对象路径解析失败，修改 WCFG 波形选择为测试平台的实际信号数组后重新执行成功，RTL 无需修改。

程序由 RISC-V GNU assembler、linker 和 objcopy 生成 256 字的真实 RV32I 指令镜像。参考模型以 Python 整数和逐字节存储实现独立指令语义，从镜像生成 20 个场景、129 个指令边沿期望值。Testbench 在真实 Core + IMEM + DMEM 上逐边沿核对 PC、取指、实际执行门控、写入通道、Commit Trace、停止原因以及所有 32 个 RF 存储项和 256 个 DMEM 字的变化。

- [测试程序汇编源文件](../../../../../software/tests/single_cycle/rv32i_core_test.S)
- [实际指令镜像](../../../../../software/tests/single_cycle/rv32i_core_test.hex)
- [独立参考模型](../../../../../software/tests/single_cycle/rv32i_core_reference.py)
- [逐指令参考数据](../../../../../software/tests/single_cycle/rv32i_core_expected.txt)
- [参考场景及期望提交数](../../../../../software/tests/single_cycle/rv32i_core_scenarios.txt)

| 范围 | 实测数量 |
|---|---:|
| 初始复位 | 20 |
| 20 场景指令边沿 | 129 |
| 场景结束后 sticky halt 检查 | 60 |
| 场景结束后复位 | 20 |
| 运行中等待合法 Store 时再次复位 | 3 |
| 合计 | 232 |

129 个场景边沿包含 109 次成功提交和 20 次停止/故障；另有运行中复位前两次成功的设置指令，因此实际有效提交总数为 111。主程序成功提交 79 条动态指令并在 EBREAK 停止。全部 38 条可正常提交的基础指令以及 ECALL、EBREAK 两种系统停止指令均由实际波形确认。所有六种分支均发生过 taken 和 untaken。实际指令覆盖表通过 VCD 中的提交/停止记录与 GNU objdump 反汇编交叉核对，见 [instruction_coverage.csv](instruction_coverage.csv)。

### 故障和系统停止场景

| 场景 | 起始 PC | 验证行为 | 停止原因码 |
|---:|---|---|---:|
| 0 | 00000000 | 完整 RV32I 程序、循环和两个函数调用，EBREAK | A |
| 1 | 00000200 | ECALL | 9 |
| 2 | 00000220 | 非法零指令 | 3 |
| 3 | 00000240 | RV32M 编码 | 3 |
| 4 | 00000260 | CSR 编码 | 3 |
| 5 | 00000202 | 非对齐复位 PC 与 IMEM 错误同时发生 | 1 |
| 6 | 00000280 | 合法链接跳转到 IMEM 越界地址，下一取指报错 | 2 |
| 7 | 000002A0 | 已取分支目标非对齐 | 4 |
| 8 | 000002C0 | 未取分支忽略非对齐目标，后续 EBREAK | A |
| 9 | 000002E0 | JAL 目标非对齐，禁止链接写回 | 4 |
| 10 | 00000300 | JALR 清除 bit 0 后仍非对齐，禁止链接写回 | 4 |
| 11 | 00000320 | LW 地址非对齐 | 5 |
| 12 | 00000340 | SH 地址非对齐，保护已有数据 | 6 |
| 13 | 00000360 | LW 范围错误 | 7 |
| 14 | 00000380 | SW 范围错误，截断地址别名保护 | 8 |
| 15 | 000003A0 | SH 同时非对齐及越界，对齐优先 | 6 |
| 16 | 000003C0 | 保留 Store funct3 | 3 |
| 17 | 000003E0 | LH 非对齐 | 5 |
| 18 | 000003EC | SW 非对齐 | 6 |
| 19 | 00000400 | 复位 PC 超出 IMEM 范围 | 2 |

每个场景停止后检查三次时钟上升沿，确保 PC、状态、trace payload、RF 和 DMEM 保持且 commit_valid 为零。同步复位后检查 PC/状态/trace 清零及 RF/DMEM 保持，另在实际待提交的 SW 前断言复位验证写入抑制。

## 4. 波形与 Commit Trace

下列路径相对仓库根目录，均为实际生成的非空本地构建产物。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/rv32i_core/iverilog/run.5SkNrbXh/rv32i_system_top_tb.vcd` | 748455 |
| WDB | `build/legacy/single_cycle/rv32i_core/xsim/run.NI8S70po/rv32i_system_top_tb.wdb` | 1770123 |
| WCFG | `build/legacy/single_cycle/rv32i_core/xsim/run.NI8S70po/rv32i_system_top_tb.wcfg` | 7135 |

独立解析 VCD，提取全部 232 个观察时刻的实际信号，对逐指令的取指和下一 PC、上升沿前执行使能、写入通道、上升沿后 trace payload、故障/停止和复位进行交叉核对。131 个指令边沿（含运行中复位前两个设置指令）与参考数据一致，111 条实际有效提交与两个仿真日志一致。见 [vcd_samples.csv](vcd_samples.csv)。

主程序最终存储签名在 0x1000、0x1004、0x1008、0x100C 的值分别为 FFFF0701、FFFF0701、00000012、00000000。循环求和 15 加两次函数调用（+1、+2）得到 18；最后一个字为零，验证分支跳过了所有非预期路径写入。测试平台通过逐上升沿全存储区比较核对实际签名。

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 5. 完整系统综合

Vivado 2024.1.1 执行 `bash scripts/synthesis/single_cycle/run_rv32i_synth.sh`，out-of-context 顶层 rv32i_system_top，目标 xc7z020clg400-1。综合配置为 RESET_VECTOR=0、IMEM/DMEM 各 256 字、IMEM_BASE_ADDR=0、DMEM_BASE_ADDR=0x1000、实际测试 ROM 镜像。退出码 0，实际 checkpoint `build/legacy/single_cycle/rv32i_core/synth/run.6DkL9Ua5/rv32i_core_synth.dcp`（384386 字节）。

| 资源 | 实际用量 | 利用率 |
|---|---:|---:|
| Slice LUT 总数 | 1342 | 2.52% |
| Logic LUT | 1166 | 2.19% |
| Distributed RAM LUT | 176 | 1.01% |
| FF | 139 | 0.13% |
| Latch | 0 | 0% |
| BRAM | 0 | 0% |
| DSP | 0 | 0% |
| CARRY4 | 64 | — |

RF 和 DMEM 均综合为分布式 RAM，RF 使用 48 个 LUTRAM LUT、DMEM 使用 128 个 LUTRAM LUT。综合的组合优化和层次重建将 IMEM 与部分 Core 逻辑合并在 pc_reg 层次下，独立模块资源不能简单相加，资源表对应实际带测试镜像系统网表。

组合环路检查：Vivado LUTLP-1 DRC 为 0 violations，check_timing 报告 loops=0、latch_loops=0，利用率报告 Latch=0。

综合日志 0 errors、0 critical warnings、17 warnings，涉及 ImmGen 未使用的 opcode 位、JALR 清除 alu_result[0]、并行综合条件。时序报告另有独立综合时钟缓冲器/HD.CLK_SRC 相关警告，保留实际报告。

- [资源利用率](logs/utilization.rpt)
- [分层资源利用率](logs/hierarchical_utilization.rpt)
- [综合日志](logs/vivado_synth.txt)
- [组合环路 DRC](logs/combinational_loops.rpt)
- [check_timing](logs/check_timing.rpt)
- [网表属性](logs/design_properties.rpt)

## 6. 关键路径与时序状态

v0.1 尚未指定完整系统的物理时钟约束。本次首先保存无用户时钟约束的综合后路径，再使用独立的 10.000 ns（100 MHz）分析参考周期检查寄存器到寄存器的建立时间路径。实际综合后时序结果如下。

| 指标 | 10 ns 分析参考结果 |
|---|---:|
| WNS | -9.631 ns |
| TNS | -7340.661 ns |
| 建立时间失败端点 | 1681 / 2184 |
| WHS | +0.283 ns |
| THS | 0.000 ns |
| WNS 对应的数据路径延迟 | 19.319 ns |
| WNS 对应的逻辑延迟 | 5.278 ns |
| WNS 对应的布线估计 | 14.041 ns |

WNS 路径由 core/pc_reg/pc_reg[28] 发起，经过取指范围/ROM、Decoder、ALU 运算、DMEM 地址/读数据、LSU 与写回组合逻辑，终止于 RF 的 RAMD32 写数据输入。该路径包含 25 级组合单元（4 个 CARRY4 和 21 个 LUT）。PC 到数据写回的长组合路径与单周期数据通路一致。10 ns 参考周期未达到，报告对应所需周期估计约 19.631 ns（约 50.9 MHz）。综合后的布线和时钟延迟为估计值，实际最大时钟频率应由完成布局布线后的约束时序决定。

- [无约束路径报告](logs/timing_unconstrained.rpt)
- [10 ns 参考时序汇总](logs/timing_summary.rpt)
- [寄存器到寄存器关键路径](logs/critical_paths.rpt)

### 50 MHz 时钟约束下重新综合

使用 `bash scripts/synthesis/single_cycle/run_rv32i_synth.sh 20` 重新综合同一系统配置及测试镜像。Vivado 在综合前读取 [20 ns XDC 约束](logs/clock_20ns/clock_constraint.xdc)，综合日志确认完成 XDC 约束处理及 Timing Optimization。此次运行退出码为 0，checkpoint 位于 `build/legacy/single_cycle/rv32i_core/synth/run.EJW6UAr0/rv32i_core_synth.dcp`（384338 字节）。

| 指标 | 原 100 MHz 分析参考 | 50 MHz 约束重新综合 |
|---|---:|---:|
| 时钟周期 | 10.000 ns | 20.000 ns |
| WNS | -9.631 ns | +0.369 ns |
| TNS | -7340.661 ns | 0.000 ns |
| 建立时间失败端点 | 1681 / 2184 | 0 / 2184 |
| WHS | +0.283 ns | +0.283 ns |
| THS | 0.000 ns | 0.000 ns |
| 保持时间失败端点 | 0 / 2184 | 0 / 2184 |
| 关键数据路径延迟 | 19.319 ns | 19.319 ns |
| Slice LUT | 1342 | 1342 |
| FF | 139 | 139 |

50 MHz 综合后的时序报告显示全部已指定约束满足，组合环路及 Latch 均为零。逻辑 LUT 1166、LUTRAM 176、CARRY4 64、BRAM 与 DSP 均为零，资源用量与首次综合一致。综合阶段 0 errors、0 critical warnings、17 warnings；时序报告另有 OOC 时钟源 HD.CLK_SRC 未设置的警告。50 MHz 的建立时间裕量为 0.369 ns，实际布局布线可能改变布线延迟和时钟偏斜，后续需要物理实现确认裕量。

- [50 MHz 综合日志](logs/clock_20ns/vivado_synth.txt)
- [50 MHz 时序汇总](logs/clock_20ns/timing_summary.rpt)
- [50 MHz 关键路径](logs/clock_20ns/critical_paths.rpt)
- [50 MHz 资源报告](logs/clock_20ns/utilization.rpt)
- [50 MHz 分层资源报告](logs/clock_20ns/hierarchical_utilization.rpt)
- [50 MHz 组合环路 DRC](logs/clock_20ns/combinational_loops.rpt)
- [50 MHz check_timing](logs/clock_20ns/check_timing.rpt)

## 7. 完成状态与未验证项

- 11 个既有 Testbench 在两种仿真器上的全部 22 次回归通过。
- 完整 RV32I 系统在两种仿真器上分别通过 232 项自检，40 条基础指令覆盖；精确故障状态和写入保持通过。
- XC7Z020 完整系统综合通过，组合环路和 Latch 为零。
- 原 100 MHz 分析参考周期建立时间未达到，50 MHz 约束重新综合后建立及保持时间均通过。FPGA 布局布线、板级运行、正式 RISC-V architectural test suite 尚未执行。
- MDU、RV32M 执行、完整陷阱/CSR、Cache、AXI 和流水线超出当前集成范围。

下一步建议独立开发 MDU，后续再按 v0.1 集成 RV32M 执行结果选择，同时考虑单周期关键路径和目标时钟。当前任务停在 RV32I Core 集成。
