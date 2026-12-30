# 下一 PC 控制（Next-PC Logic）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现及数据通路

next_pc_logic 复用既有 decode_ctrl_pkg 编码，选择外部 pc_plus4、pc + imm 或清除 bit 0 的 alu_result。实际发生 Branch、JAL 或 JALR 跳转时，检查选定目标是否四字节对齐。未跳转 Branch 仅选择 pc_plus4，不产生 target_misaligned。PC 寄存器、当前 PC 对齐及访问范围检查、执行门控由 v0.1 外部数据通路负责。

当前 instruction_fetch 内部已包含 pc_plus4，完整 Core 的连接方案采用同一个 PC+4 计算结果供下一 PC 选择和写回使用。当前已验证顺序取指 RTL 及接口均未变更。

- [RTL](../../../../../rtl/cores/rv32/single_cycle/core/next_pc_logic.sv)
- [接口规范及取指连接](../../specifications/next_pc_logic.md)
- [Testbench](../../../../../verification/cores/single_cycle/tb/next_pc_logic_tb.sv)
- [Branch Unit 验证](../branch_unit/verification.md)

## 2. 功能仿真

| 命令（相对架构目录） | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_next_pc_tb.sh | Icarus Verilog 11.0 | 45/45 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_next_pc_xsim.sh | XSim 2024.1.1 | 45/45 | 0 | 0 |

仿真于 90 ns 结束。两种仿真器均通过全部自检，45 条 PASS 日志逐项一致。23 项直接输入测试与 22 项真实指令组合通路测试使用独立 next_pc_logic 实例。

| 编号 | 内容 |
|---|---|
| 0001–0003 | 顺序选择，外部 PC+4 复用，32 位地址空间回绕 |
| 0004–0009 | 取分支与不取分支、正负偏移、对齐、上下边界回绕 |
| 0010–0013 | JAL 双向跳转、对齐、回绕 |
| 0014–0019 | JALR 四种低两位组合、最大地址及零 |
| 0020–0023 | X/Z 选择、未知分支结果、恢复正常 |
| 0024–0035 | 真实指令编码的六种分支各取与不取，含 B 型偏移边界 |
| 0036–0039 | JAL 正负最大偏移、四字节对齐及零偏移 |
| 0040–0043 | JALR I 型正负边界、清零后仍不对齐、ALU 地址回绕 |
| 0044–0045 | 保留分支编码与 ADDI 顺序路径 |

真实指令组合测试实例化 instruction_decoder、immediate_generator、alu、branch_unit、next_pc_logic 以及按 v0.1 连接的 ALU 操作数选择。检查实际立即数、下一 PC 选择、分支条件、地址及故障输出，JALR 额外检查实际 ALU 求和，JAL/JALR 检查 PC+4 写回请求及无访存请求。本测试覆盖组合通路，整核时钟边沿上的 PC/RF 提交及最终故障门控仍需集成验证。

初次 XSim 在受限环境下初始化失败，获得 Vivado 运行权限后重新执行成功。XSim 展开日志含一条 VRFC 10-3645 提示测试平台的 Decoder 输出 opcode 未连接，该输出在本组合通路测试中无需使用。原始日志副本如下。

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形

实际波形保存于下列本地路径（相对仓库根目录），可通过脚本重建。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/next_pc_logic/iverilog/run.atCep5mC/next_pc_logic_tb.vcd` | 20587 |
| WDB | `build/legacy/single_cycle/next_pc_logic/xsim/run.SO5yr3pg/next_pc_logic_tb.wdb` | 45801 |
| WCFG | `build/legacy/single_cycle/next_pc_logic/xsim/run.SO5yr3pg/next_pc_logic_tb.wcfg` | 6016 |

独立解析 VCD 中全部 45 个采样点，核对两种仿真器的原始输入、输出及参考地址选择、掩码与对齐判断。组合通路样本同时核对分支比较、PC+4 及 JALR ALU 求和。全部一致，详见 [vcd_samples.csv](vcd_samples.csv)。

| 用例 | 指令或选择 | PC | imm | alu_result | next_pc | target_misaligned |
|---|---|---|---|---|---|---:|
| 0004 | Branch 未跳转 | 00001000 | 00000002 | 00000003 | 00001004 | 0 |
| 0007 | Branch 跳转 | 00001000 | 00000002 | 00000000 | 00001002 | 1 |
| 0015 | JALR，低位 01 | 00001000 | 00000010 | 00002001 | 00002000 | 0 |
| 0017 | JALR，低位 11 | 00001000 | 00000010 | 00002003 | 00002002 | 1 |
| 0038 | JAL，负偏移边界 | 00001000 | FFF00000 | 00000000 | FFF01000 | 0 |
| 0041 | JALR，负偏移边界 | 00001000 | FFFFF800 | 00001801 | 00001800 | 0 |
| 0042 | JALR，清零后未对齐 | 00001000 | FFFFFFFF | 00002003 | 00002002 | 1 |

## 4. FPGA 独立综合

Vivado 2024.1.1 使用 `bash scripts/synthesis/single_cycle/run_next_pc_synth.sh` 执行 next_pc_logic 的 out-of-context 综合，目标器件 xc7z020clg400-1，退出码 0。成功生成 checkpoint `build/legacy/single_cycle/next_pc_logic/synth/run.FFA9u6CN/next_pc_logic_synth.dcp`（21422 字节）。

| 资源 | 用量 |
|---|---:|
| Slice LUTs / Logic LUTs | 65（0.12%） |
| CARRY4 | 8 |
| FF | 0 |
| Latch | 0 |
| Distributed RAM LUTs | 0 |
| BRAM | 0 |
| DSP | 0 |

CARRY4 用于 PC+imm 加法器。pc_plus4 与 alu_result 均作为输入，综合模块只包含一条 32 位加法数据通路、JALR 目标掩码、下一 PC 选择及对齐检测。综合无 error 或 critical warning，3 条 warning 中两条 Synth 8-7129 提示 alu_result[0] 未使用（JALR 固定清零），一条 Synth 8-7080 表示未满足并行综合条件。初次综合由于 Tcl 缓存权限出现 Common 17-741 警告，最终在 Vivado 运行权限下重新综合成功。

最长无约束路径从 imm[1] 到 next_pc[31]，路径估计 4.570 ns（逻辑 1.997 ns，估计布线 2.573 ns），包含 8 个 CARRY4、1 个 LUT2 和 1 个 LUT6。独立模块无用户时序约束，整核实际时序与故障门控路径需在集成和实现后验证。

- [综合日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [时序报告](logs/timing_summary.rpt)
- [网表属性报告](logs/design_properties.rpt)

## 5. 结论

45 项功能自检及 XC7Z020 独立综合通过，真实组合通路支持全部条件分支和 JAL/JALR。后续建议开发 Load/Store Unit（LSU），以完善地址对齐、字节访问和载入扩展。完整 Core 的 PC 更新、写回故障门控及整核时序仍待集成验证。
