# 指令译码与控制单元（Instruction Decoder & Control Unit）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现

instruction_decoder 从 32 位指令提取 opcode、funct3、funct7、rs1、rs2、rd，并生成立即数格式、ALU 操作和操作数选择、执行结果选择、访存、写回、下一 PC、分支及停止控制。复用 alu_op_pkg 和 imm_sel_pkg，通过 decode_ctrl_pkg 统一新增选择编码。非法指令输出安全默认控制，所有写入、读取、分支及停止请求均清零，由 illegal_instr 通知外部执行门控。ECALL 和 EBREAK 分别产生独立停止请求。FENCE 根据 v0.1 单核有序存储结构顺序执行，支持 RV32I 兼容保留字段。RV32M、CSR、FENCE.I 与其他未支持编码均判非法。

- [RTL](../../../../../rtl/common/decoder/instruction_decoder.sv)
- [共享控制编码](../../../../../rtl/common/packages/decode_ctrl_pkg.sv)
- [设计规范](../../specifications/instruction_decoder.md)
- [完整控制信号表](../../specifications/instruction_decoder_control_table.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/instruction_decoder_tb.sv)

根目录及架构目录的中英文 README 已更新。当前验证范围为独立译码器，后续通过 Core 集成验证执行门控及其他数据通路。

## 2. 功能仿真

从仓库根目录实际运行三个脚本，Vivado 环境已加载。

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_decoder_tb.sh | Icarus Verilog 11.0 | 2318/2318 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_decoder_xsim.sh | Vivado XSim 2024.1.1 | 2318/2318 | 0 | 0 |
| bash scripts/synthesis/single_cycle/run_decoder_synth.sh | Vivado 2024.1.1 | 综合成功 | 0 | 0 |

每项自检比较全部原始指令字段和 22 位组合控制输出。非法指令额外检查副作用请求清零。两种仿真器的 2318 项 PASS 标记顺序与期望一致，仿真均于 4636 ns 结束。Icarus 编译日志为空，XSim 编译及展开成功。

| 用例编号 | 覆盖内容 | 合法 | 非法 |
|---|---|---:|---:|
| 0001–0040 | 全部 40 条 RV32I 基础指令 | 40 | 0 |
| 0041–0056 | x0 HINT、FENCE 变体、未支持指令、未知译码字段及恢复 | 6 | 10 |
| 0057–2104 | OP/OP-IMM 各 1024 组 funct7、funct3 穷举 | 781 | 1267 |
| 2105–2152 | BRANCH、LOAD、STORE、JALR、MISC-MEM、SYSTEM 各 8 组 funct3 | 17 | 31 |
| 2153–2269 | 全部 117 个未支持 opcode | 0 | 117 |
| 2270–2317 | ECALL/EBREAK 各 24 个单比特字段破坏编码 | 0 | 48 |
| 2318 | 非法指令后恢复 ADD | 1 | 0 |
| 合计 | 2318 项 | 845 | 1473 |

原始日志副本：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

以下本地构建产物已经生成并检查非空，路径相对于仓库根目录。运行脚本可重新生成波形。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/instruction_decoder/iverilog/run.3zINw3nB/instruction_decoder_tb.vcd` | 475468 |
| WDB | `build/legacy/single_cycle/instruction_decoder/xsim/run.vqdkz1eW/instruction_decoder_tb.wdb` | 270433 |
| WCFG | `build/legacy/single_cycle/instruction_decoder/xsim/run.vqdkz1eW/instruction_decoder_tb.wcfg` | 5972 |
| VCD 采样 | [vcd_samples.csv](vcd_samples.csv) | 203650 |

以独立参考译码规则解析 VCD，检查原始字段及所有控制信号。2318 个实际采样与两个仿真日志逐项一致，未知字段的十进制显示差异（例如 0X 与 X）按相同未知值处理。CSV 保留实际波形的采样时间及各项输出。以下摘录部分实际结果。

| 用例 | 指令字 | 指令 | reg_write | mem_read | mem_write | illegal_instr | ecall_req | ebreak_req |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 0013 | FE532283 | LW | 1 | 1 | 0 | 0 | 0 | 0 |
| 0018 | FC7324A3 | SW | 0 | 0 | 1 | 0 | 0 | 0 |
| 0038 | 0FF0000F | FENCE | 0 | 0 | 0 | 0 | 0 | 0 |
| 0039 | 00000073 | ECALL | 0 | 0 | 0 | 0 | 1 | 0 |
| 0040 | 00100073 | EBREAK | 0 | 0 | 0 | 0 | 0 | 1 |
| 0046 | 0000100F | FENCE.I | 0 | 0 | 0 | 1 | 0 | 0 |
| 0048 | 027302B3 | MUL | 0 | 0 | 0 | 1 | 0 | 0 |
| 0056 | 00500093 | ADDI | 1 | 0 | 0 | 0 | 0 | 0 |

从仓库根目录打开实际波形：

```bash
gtkwave build/legacy/single_cycle/instruction_decoder/iverilog/run.3zINw3nB/instruction_decoder_tb.vcd
xsim build/legacy/single_cycle/instruction_decoder/xsim/run.vqdkz1eW/instruction_decoder_tb.wdb -gui \
    -view build/legacy/single_cycle/instruction_decoder/xsim/run.vqdkz1eW/instruction_decoder_tb.wcfg
```

## 4. XC7Z020 独立综合

Vivado 2024.1.1 针对 instruction_decoder 执行 out-of-context 综合，目标器件 xc7z020clg400-1。synth_design 完成，生成非空 checkpoint `build/legacy/single_cycle/instruction_decoder/synth/run.VboEmd0p/instruction_decoder_synth.dcp`（21106 字节）。

| 资源 | 实际利用 |
|---|---:|
| Slice LUTs | 56（0.11%） |
| Logic LUTs | 56 |
| Distributed RAM LUTs | 0 |
| Flip-flops | 0 |
| Latches | 0 |
| BRAM | 0 |
| DSP | 0 |

综合网表含 65 个 LUT 原语（36 LUT6、9 LUT2、8 LUT3、7 LUT4、5 LUT5），利用率报告考虑可合并 LUT 后记录 56 个逻辑 LUT。FF 和 Latch 均为零，符合纯组合译码设计。综合日志记录 0 error、0 critical warning 和 3 warning。两条 Synth 8-3917 来自当前 exec_sel 固定为 EXEC_ALU，另一条 Synth 8-7080 表示未满足并行综合条件。对已穷举二进制 funct3 的 case，Synth 8-226 提示 default 分支不可达，该分支保留以处理四态仿真中的未知选择值。

## 5. 组合逻辑路径

综合后最长无约束路径从 instr[3] 到 illegal_instr，经过三级 LUT6，路径估计为 4.393 ns（逻辑 0.372 ns，估计布线 4.021 ns）。独立译码器无时钟或 I/O 时序约束。报告中的 WNS 为 inf、TNS 为 0，尚未执行整核布局布线及约束验证。

- [Vivado 综合原始日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [时序报告](logs/timing_summary.rpt)
- [网表属性报告](logs/design_properties.rpt)

## 6. 结论与后续验证

独立译码器通过 2318 项自检及 XC7Z020 独立综合。后续建议开发 Branch Comparator 与 Next-PC Control，验证六种分支条件、JAL/JALR 目标地址，以及与外部故障和停止门控的组合行为。整核集成、访存地址故障及实际提交行为仍待验证。
