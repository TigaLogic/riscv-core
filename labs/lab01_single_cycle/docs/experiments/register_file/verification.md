# 寄存器堆（RF）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现及变更

寄存器堆使用 32 × 32 位数组表示 RV32IM 的 32 个整数寄存器，两个 5 位地址独立组合读取，一个同步写端口在 clk 上升沿按照 reg_write 和 rd 更新。读 x0 固定返回零且禁止写入 x0，x1–x31 在首次写入前的值未指定，普通寄存器无复位或初始化过程。

接口采用 v0.1 数据通路的 rs1、rs2、rd、wb_data、rs1_data 和 rs2_data 信号。reg_write 输入接收未来 core 控制逻辑的最终写使能 rf_we，以便与 Decoder 和 Write-back 集成。

- [RTL](../../../../../rtl/common/register_file/register_file.sv)
- [设计规范](../../specifications/register_file.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/register_file_tb.sv)
- [v0.1 单周期数据通路](../../architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)

| 文件（相对仓库根目录） | 内容 |
|---|---|
| rtl/common/register_file/register_file.sv | 32 个整数寄存器的 2R/1W 实现 |
| verification/cores/single_cycle/tb/register_file_tb.sv | 1114 项双读端口、写入和保持自检 |
| scripts/simulation/single_cycle/run_rf_tb.sh | Icarus 编译、仿真及 VCD 保存 |
| scripts/simulation/single_cycle/run_rf_xsim.sh、rf_wave.tcl | XSim 仿真、WDB/WCFG 保存 |
| scripts/synthesis/single_cycle/run_rf_synth.sh、synth_rf.tcl | XC7Z020 独立综合与报告 |
| docs/specifications/register_file.md | 接口、读写时序及 FPGA 推断规范 |
| docs/experiments/register_file/ | 实际仿真、资源、时序记录和波形采样 |

根目录及架构目录的双语 README 增加寄存器堆入口。已有 IMEM、PC、取指集成的 RTL、测试、脚本和原始实验记录保持原样。

## 2. 功能仿真

从仓库根目录实际执行：

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_rf_tb.sh | Icarus Verilog 11.0 | 1114/1114 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_rf_xsim.sh | Vivado XSim 2024.1.1 | 1114/1114 | 0 | 0 |

两个仿真器均输出 `PASS: all 1114 register file checks passed.`。每项检查同时比较两个读端口，功能激励时钟周期为 10 ns，仿真在 2546 ns 结束。Testbench 以四态严格比较检查已知的寄存器值，并设置仿真超时保护。

| 用例 | 验证内容 |
|---|---|
| 0001–0003 | 首次写入前的 x0 恒零及尝试写 x0 |
| 0004–0034 | 通过写端口写入并验证 x1–x31 |
| 0035–1058 | 全部 1024 个有序读地址组合，覆盖同地址、不同地址及 x0 |
| 1059–1074 | 再次尝试写 x0、禁用写入、双端口读写冲突、连续覆盖写、x1/x31、三地址独立 |
| 1075–1082 | 高电平改变写入信号、下降沿保持、上升沿写入、高低电平组合读 |
| 1083–1114 | 所有寄存器最终读回 |

首次实现已通过两个仿真器的 1112 项检查，随后补充 rd 与 rs1、rs2 均不相同的写入场景，确认两个读出的其他寄存器保持不变，并在最终读回验证目标寄存器。最终 Testbench 的 1114 项检查在两种仿真器中均通过。原先运行目录保存在本地 build/。

原始日志副本：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

下列路径相对于仓库根目录，为本地构建产物；仿真脚本可重新生成。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/register_file/iverilog/run.aZ4VksL9/register_file_tb.vcd` | 153540 |
| WDB | `build/legacy/single_cycle/register_file/xsim/run.f74brj3C/register_file_tb.wdb` | 45675 |
| WCFG | `build/legacy/single_cycle/register_file/xsim/run.f74brj3C/register_file_tb.wcfg` | 2500 |
| VCD 采样结果 | [vcd_samples.csv](vcd_samples.csv) | 1114 条 |

独立解析最终 VCD 的 2303 个时间点，依据写端口实际激励维护期望寄存器状态。x0 初始为零，其他寄存器在有效写入后纳入比较。255 个上升沿中，正确接受 38 次普通寄存器写入，正确阻止 2 次 x0 写入。全部已知读地址的波形值及 1114 组采样与期望一致，两种模拟器的自检结果逐项相同。

以下为关键实测采样，数据字段为十六进制。

| 用例 | 时间（ns） | clk | reg_write | rd | wb_data | rs1 / rs1_data | rs2 / rs2_data |
|---|---:|---:|---:|---:|---|---|---|
| 0001 | 1 | 0 | 0 | 0 | 00000000 | 0 / 00000000 | 0 / 00000000 |
| 0003 | 16 | 1 | 1 | 0 | FFFFFFFF | 0 / 00000000 | 0 / 00000000 |
| 1062 | 2396 | 1 | 0 | 15 | 00000000 | 15 / AAAA0F0F | 0 / 00000000 |
| 1063 | 2402 | 0 | 1 | 7 | 89ABCDEF | 7 / A2A20707 | 7 / A2A20707 |
| 1064 | 2406 | 1 | 1 | 7 | 89ABCDEF | 7 / 89ABCDEF | 7 / 89ABCDEF |
| 1072 | 2446 | 1 | 1 | 20 | 13579BDF | 3 / A6A60303 | 17 / B4B41111 |
| 1075 | 2458 | 1 | 1 | 9 | FEDCBA98 | 9 / ACAC0909 | 10 / AFAF0A0A |
| 1076 | 2461 | 0 | 1 | 9 | FEDCBA98 | 9 / ACAC0909 | 10 / AFAF0A0A |
| 1077 | 2466 | 1 | 1 | 9 | FEDCBA98 | 9 / FEDCBA98 | 10 / AFAF0A0A |
| 1081 | 2478 | 1 | 0 | 10 | 00000000 | 1 / 80000001 | 31 / FFFFFFFF |
| 1082 | 2482 | 0 | 0 | 10 | 00000000 | 7 / 00000000 | 0 / 00000000 |
| 1103 | 2524 | 0 | 0 | 10 | 00000000 | 20 / 13579BDF | 11 / AEAE0B0B |

用例 1063–1064 展示两个读端口在上升沿之前读取 x7 旧值，写入后同时返回新值。用例 1075–1077 验证高电平和下降沿不会触发写入。用例 1072 与 1103 联合验证写入 x20 时 x3 和 x17 的读数据保持正确，并确认 x20 的新值被写入。

从仓库根目录打开波形：

```bash
gtkwave build/legacy/single_cycle/register_file/iverilog/run.aZ4VksL9/register_file_tb.vcd
xsim build/legacy/single_cycle/register_file/xsim/run.f74brj3C/register_file_tb.wdb -gui \
  -view build/legacy/single_cycle/register_file/xsim/run.f74brj3C/register_file_tb.wcfg
```

## 4. FPGA 独立综合及 RAM 映射

从仓库根目录实际执行：

```bash
bash scripts/synthesis/single_cycle/run_rf_synth.sh
```

Vivado 2024.1.1 对 register_file 执行 `synth_design -mode out_of_context -part xc7z020clg400-1`，脚本退出码 0。

| 资源 | 使用量 | 器件可用量 | 占比 |
|---|---:|---:|---:|
| Slice LUTs（合计） | 113 | 53200 | 0.21% |
| LUT as Logic | 65 | 53200 | 0.12% |
| LUT as Distributed RAM | 48 | 17400 | 0.28% |
| Slice Registers / FF | 0 | 106400 | 0.00% |
| BRAM Tile | 0 | 140 | 0.00% |
| DSP | 0 | 220 | 0.00% |

**实际推断为分布式 RAM。** 综合 RTL Component Statistics 识别了一个 32 × 32 位（1024 bit）RAM。分布式 RAM 映射表识别 regs_reg 为 Implied RAM（32 × 32），映射报告列出 RAM32M × 12。后续的最终 cell usage 表列出 RAM32M × 10、RAM32X1D × 4 以及 LUT6 × 65。

综合网表生成阶段的 Unisim Transformation Summary 进一步将这些内存单元展开为 68 个 RAMD32 和 20 个 RAMS32 内部原语，与最终资源报告的 primitive table 一致。RAM32M/RAM32X1D 对应多个内部存储原语；实际 LUT 存储资源以 report_utilization 中的 48 个 LUT as Distributed RAM 为准。65 个逻辑 LUT 用于包括双端口 x0 读出屏蔽和写入使能判定在内的组合控制。

架构可写状态为 31 × 32 = 992 bit。RTL 数组保留 32 个地址位置以支持自然的 5 位索引，双独立读口需要多端口物理组织。实际存储资源全部由 LUTRAM 实现，无普通触发器、无 BRAM。RTL 使用同步写入和组合读取的推断模板，没有引入厂商专用原语。

综合阶段报告 0 errors、0 critical warnings、1 warning（Synth 8-7080，并行综合条件未满足）。时序报告的 Timing 38-493 与 Timing 38-242 对应该 OOC 设计未指定时钟源和 HD.CLK_SRC。

| 时序项目 | 实际结果 |
|---|---|
| 最大无约束路径（慢工艺角，综合后估计） | 3.405 ns |
| 路径 | regs_reg_r1_0_31_0_5/RAMA/CLK → rs1_data[0] |
| 逻辑延迟 | 1.468 ns |
| 连线估计延迟 | 1.937 ns |
| WNS / TNS | 无用户约束，报告显示 inf / 0.000 |

v0.1 当前未规定独立模块的时钟周期与 I/O 约束。上述路径为未布局布线的估计，整核时钟频率与时序收敛待集成实现后验证。

- [综合原始日志](logs/vivado_synth.txt)
- [资源利用率及实际 RAM 原语报告](logs/utilization.rpt)
- [含无约束路径的时序报告](logs/timing_summary.rpt)
- [设计属性](logs/design_properties.rpt)
- 本地综合 checkpoint：`build/legacy/single_cycle/register_file/synth/run.EBSH6hVA/register_file_synth.dcp`（24658 字节）

## 5. 验收及后续

寄存器堆 RTL、设计规范、自检式 Testbench、1114 项行为检查、波形和 XC7Z020 独立综合均已完成。建议后续开发 Instruction Decoder（指令译码器），然后通过 rs1、rs2 和 rd 等接口接入寄存器堆并验证组合读与回写控制。当前等待用户审核。
