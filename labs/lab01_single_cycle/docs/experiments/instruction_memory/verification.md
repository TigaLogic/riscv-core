# 指令存储器（IMEM）实验与交付记录

日期：2026-12-18  
架构：RV32IM Single-Cycle Architecture v0.1  
目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. 输入与仓库组织

已读取原始 RV32IM_Codex_Handoff_Task_02_1.zip，通过 ZIP 完整性检查。对比解压目录中已开发的 RTL、测试平台和脚本，保留已有开发成果。导入的三个架构文件、两个原始 hex 镜像及原始交接文件均与 ZIP 中对应条目逐字节一致。

- [原始交接文档](../../../../../docs/handoffs/instruction_memory_handoff.md)
- [系统架构图 v0.1](../../architecture/RV32IM_System_Architecture_v0.1.png)
- [详细数据通路图 v0.1](../../architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)
- [可编辑架构图](../../architecture/RV32IM_Architecture_v0.1.drawio)

以下清单保留首次迁移时的目录名。当前路径见[工程架构](../../../../../docs/development/repository_architecture.md)。

现有实现迁移至 rv32im-single-cycle/，公共模块目录为 common/rtl/。其他规划微架构待对应开发任务开始时建立。根目录已增加 AGENTS.md，纳入本仓库开发规范及参考 rtl-ip-library AGENTS.md 中适用的协作约定。现有 Git 元数据不可用，git status 无法获得提交差异。

## 2. 新增及修改文件

| 路径（相对仓库根目录） | 操作 |
|---|---|
| AGENTS.md | 新增仓库架构、命名、RTL、验证、证据及 Git 约定 |
| README.md、README.zh-CN.md、.gitignore | 更新架构路线、入口及构建产物忽略规则 |
| common/rtl/.gitkeep | 新增公共 RTL 目录占位 |
| rv32im-single-cycle/README.md、README.zh-CN.md | 迁移并更新架构文档 |
| rv32im-single-cycle/rtl/memory/instruction_memory.sv | 迁移已完善的 IMEM RTL |
| rv32im-single-cycle/verification/tb/instruction_memory_tb.sv | 迁移 40 项自检测试平台 |
| rv32im-single-cycle/verification/data/ | 迁移 imem_test.hex、imem_small_test.hex、imem_sparse_test.hex |
| rv32im-single-cycle/docs/architecture/ | 迁移 3 个 v0.1 架构文件 |
| rv32im-single-cycle/docs/specifications/instruction_memory.md | 迁移并更新验证记录链接 |
| rv32im-single-cycle/scripts/ | 迁移 5 个脚本，其中 3 个运行脚本更新实验产物路径 |
| rv32im-single-cycle/docs/experiments/instruction_memory/ | 新增本轮实验记录、原始日志副本、VCD 采样结果，保留历史验证证据 |
| rv32im-single-cycle/build/ | 保存本轮及历史构建产物，Git 忽略 |
| rv32im-single-cycle/rtl/core/、rtl/top/、verification/programs/、constraints/ | 新增用户指定的目录及 .gitkeep |
| docs/handoffs/instruction_memory_handoff.md | 归档原始交接文件 |

原始 ZIP 保留在用户下载目录。首次开发与验证记录见 [initial_run/verification.md](initial_run/verification.md)，历史构建产物位于 build/legacy/single_cycle/instruction_memory_initial/。

## 3. RTL 实现

[RTL](../../../../../rtl/cores/rv32/single_cycle/memory/instruction_memory.sv) 与 [设计规范](../../specifications/instruction_memory.md) 对应。

- 默认 256 × 32 bit，容量 1 KiB，基地址默认为 0。
- imem_addr[31:0] 为字节地址，imem_rdata[31:0] 为组合读出的指令，imem_access_fault 为访问故障。
- ROM 初始化先填零，再由可选的 INIT_FILE 使用 $readmemh 载入 32 位字数据，支持非二次幂深度及稀疏初始化。
- 对齐判定与完整无符号偏移范围判定独立于截断索引。非法访问数据为零，故障为 1。
- 仿真时静态检查深度为正、基地址字对齐、内存区间不跨 32 位地址空间。
- 原始草稿使用 always_comb 内的常量位选择，Icarus 产生敏感列表扩大提示。将地址计算和合法判定调整为连续赋值后，编译日志为空。RTL 在本次目录重组中沿用该已验证实现。

## 4. 仿真结果

从仓库根目录实际运行：

| 命令 | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_imem_tb.sh | Icarus Verilog 11.0 | 40/40 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_imem_xsim.sh | XSim 2024.1.1 | 40/40 | 0 | 0 |
| Icarus 脚本附带非法参数测试 | Icarus Verilog 11.0 | 3/3 | 0 | 0（整个脚本） |

使用本机 Vivado 权限执行 XSim。编译及展开成功，两个模拟器均输出 PASS: all 40 IMEM checks passed.，逐项确认了 01–40 的 PASS 标记。XSim 在 40 ns 结束。

| 用例 | 深度 | 基地址 | 镜像 | 验证内容 |
|---|---:|---|---|---|
| 01–15 | 256 | 0x00000000 | imem_test.hex | RV32I/M 指令、零字、末地址、对齐及越界、索引别名、故障恢复 |
| 16–22 | 3 | 0x00001000 | imem_small_test.hex | 非二次幂深度、重定位、下溢、边界、对齐及别名 |
| 23–26 | 1 | 0xFFFFFFFC | 空字符串 | 默认零填充、地址空间末端、未对齐及回绕 |
| 27–40 | 5 | 0x80000004 | imem_sparse_test.hex | 高位无符号基地址、稀疏零填充、边界、别名及恢复 |

三项非法配置分别在 0 ns 触发预期的 fatal 诊断，脚本验证非零仿真退出及错误文本。

- [非法深度](logs/invalid_depth.txt)
- [非法基地址](logs/invalid_base.txt)
- [地址空间回绕](logs/invalid_wrap.txt)

本次原始日志副本：

- Icarus [工具版本](logs/iverilog_version.txt)、[编译日志](logs/iverilog_compile.txt)、[仿真日志](logs/iverilog_sim.txt)
- XSim [编译日志](logs/xvlog.txt)、[展开日志](logs/xelab.txt)、[仿真日志](logs/xsim.txt)

## 5. 波形验证

波形是本地构建产物，表中 build/ 路径相对于仓库根目录。GitHub 仓库保留日志及实测采样数据，完整波形可使用仿真脚本重新生成。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/imem_tb.vcd` | 8043 |
| WDB | `build/legacy/single_cycle/xsim/run.BqtIVwMA/imem_tb.wdb` | 28887 |
| WCFG | `build/legacy/single_cycle/xsim/run.BqtIVwMA/imem_tb.wcfg` | 8451 |
| VCD 实测数据 | [vcd_samples.csv](vcd_samples.csv) | 40 条 |

从新 VCD 提取所有 40 个激励时间点的地址、数据、访问故障和有效信号，并与自检日志核对，全部一致。采样结果亦与历史运行的采样结果逐字节一致。

| 用例 | 时间（ns） | 地址（hex） | 完整 word_offset（hex） | word_index（hex） | 读数据（hex） | fault |
|---|---:|---|---|---|---|---:|
| 07 | 6 | 000003FC | 000000FF | FF | 00000013 | 0 |
| 12 | 11 | 00000400 | 00000100 | 0 | 00000000 | 1 |
| 22 | 21 | 00001010 | 00000004 | 0 | 00000000 | 1 |
| 24 | 23 | FFFFFFFC | 00000000 | 0 | 00000000 | 0 |
| 31 | 30 | 8000000C | 00000002 | 2 | 00000000 | 0 |
| 35 | 34 | 80000024 | 00000008 | 0 | 00000000 | 1 |
| 40 | 39 | 80000014 | 00000004 | 4 | FEDCBA98 | 0 |

用例 12、22、35 的索引截断为零，同时故障为 1、数据为零，验证了完整偏移检查对错误取指的阻断。用例 31 的合法未初始化字保持零数据和 fault=0。所有采样均在地址改变的同一仿真时间点得到组合结果。

从仓库根目录打开实际波形：

```bash
gtkwave build/legacy/single_cycle/imem_tb.vcd
xsim build/legacy/single_cycle/xsim/run.BqtIVwMA/imem_tb.wdb -gui \
  -view build/legacy/single_cycle/xsim/run.BqtIVwMA/imem_tb.wcfg
```

## 6. FPGA 独立综合

**最终结果：PASS。** 以下保留安装前及两次器件安装后的实际运行记录。

从仓库根目录实际执行：

```bash
bash scripts/synthesis/single_cycle/run_imem_synth.sh
```

Vivado 2024.1.1 已读取 RTL 与初始化镜像，尝试以 256 字默认深度、0 基地址及测试程序镜像执行 synth_design -mode out_of_context -part xc7z020clg400-1。

首次迁移后的综合结果为退出码 1，日志包含以下诊断。

- [Device 21-436] No parts matched 'xc7z020clg400-1'
- [Common 17-162] Invalid option value specified for '-part'

[本轮综合日志](logs/vivado_synth_failed.txt) 与 [此前器件目录检查](initial_run/vivado_device_check.txt) 均已保存，后者显示 Zynq-7000 器件数量为 0。

| 项目 | 结果 |
|---|---|
| ROM 推断类型 | 待综合 |
| LUT / FF / BRAM 用量 | 待综合 |
| 时序 | 待综合 |
| DCP | 未生成 |

安装 Zynq-7000 器件支持后，使用现有综合脚本执行目标器件综合并检查实际报告。组合读的物理映射及性能由综合结果确认。

### 首次器件安装后重试（2026-12-18 02:18）

重新启动 Vivado 2024.1.1，执行独立综合脚本，仍以退出码 1 结束。目标器件 xc7z020clg400-1 未被识别。新查验的实际器件目录如下。

| Tcl 查询 | 匹配数量 |
|---|---:|
| get_parts -quiet xc7z020clg400-1 | 0 |
| get_parts -quiet xc7z* | 0 |
| get_parts -quiet xc7a* | 210 |
| get_parts -quiet xc7k* | 212 |
| get_parts -quiet xczu* | 648 |

已安装的 Artix-7、Kintex-7 和 Zynq UltraScale+ 器件在 Vivado 中可以识别。PYNQ-Z2 目标需要 Zynq-7000 器件支持。此次综合仍未产生有效资源和时序报告。

- [本次综合重试日志](logs/vivado_synth_retry_failed.txt)
- [本次 Vivado 器件目录查询日志](logs/vivado_device_check_retry.txt)

### Zynq-7000 安装后综合成功（2026-12-18 02:26）

再次从仓库根目录运行 IMEM 综合脚本，退出码为 0。Vivado 2024.1.1 成功加载 xc7z020clg400-1 器件、获取综合许可证，并确认 imem_test.hex 被成功读取。综合生成有效 checkpoint，工具报告 0 errors、0 critical warnings、20 warnings。

| 资源 | 使用量 | 器件可用量 | 占比 |
|---|---:|---:|---:|
| Slice LUTs（全部为逻辑 LUT） | 22 | 53200 | 0.04% |
| LUT as Memory | 0 | 17400 | 0.00% |
| Slice Registers / FF | 0 | 106400 | 0.00% |
| BRAM Tile | 0 | 140 | 0.00% |
| DSP | 0 | 220 | 0.00% |

22 个逻辑 LUT 由 1 个 LUT2、3 个 LUT3、10 个 LUT4、3 个 LUT5 和 5 个 LUT6 组成。综合将 ROM 固定数据和地址范围检查映射为组合逻辑。256 字镜像共包含 6 个非零指令字和 250 个零字，因此本结果适用于该测试镜像；更换程序镜像后资源用量可能变化。

20 项综合警告由 1 项并行综合条件未满足（Synth 8-7080）及 19 项输出恒零（Synth 8-3917）构成。对测试镜像全部 256 字做按位或运算后确认，警告中的全部 19 个恒零输出位均与初始化数据一致。无黑盒。

| 时序指标 | 结果 |
|---|---|
| WNS / TNS | NA，无用户时序约束 |
| 最长无约束组合路径（慢工艺角，综合后估计） | 3.921 ns |
| 路径 | imem_addr[30] → imem_rdata[0] |
| 逻辑级数 | 3 |
| 逻辑延迟 | 0.372 ns |
| 连线估计延迟 | 3.549 ns |

从综合后的 DCP 重新打开设计并执行以下命令，获取无约束时序及显式地址到读数据和故障输出端口的时序路径。

```tcl
open_checkpoint imem_synth.dcp
report_timing_summary -report_unconstrained -file timing_unconstrained.rpt
report_timing -from [get_ports imem_addr*] \
    -to [get_ports {imem_rdata* imem_access_fault}] \
    -delay_type max -max_paths 5 -file combinational_timing.rpt
```

综合后未布局布线，3.921 ns 含工具估计的连线延迟。单周期 CPU 的时钟周期及约束达成情况需要在整核实现阶段验证。

实际综合产物：

- [综合原始日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [常规时序汇总](logs/timing_summary.rpt)
- [无约束时序汇总](logs/timing_unconstrained.rpt)
- [组合路径时序明细](logs/combinational_timing.rpt)
- [时序报告生成日志](logs/report_comb_paths.txt)
- [设计属性](logs/design_properties.rpt)
- 本地综合 checkpoint：`build/legacy/single_cycle/synth/run.EPLAwrFC/imem_synth.dcp`（运行综合脚本可重新生成）

本轮仅补充综合、时序报告和文档状态，RTL 沿用前次行为验证通过的实现。

### 模块命名规范更新

实验记录与交接文件改用具体模块名称 instruction_memory。对应运行脚本在隔离目录重新执行，Icarus 和 XSim 各通过 40 项行为自检，三项非法参数检查通过，XC7Z020 独立综合通过，仍使用 22 个逻辑 LUT、0 个 FF、0 个 BRAM。三种运行脚本均将精选报告写入 docs/experiments/instruction_memory/logs/。上述原始综合、仿真日志、波形与 checkpoint 保留为主要验证证据。

## 7. 验收及后续

指令存储器（IMEM）的 RTL、模块接口、自检式 Testbench、波形、实验文档、仓库组织及 XC7Z020 独立综合已完成。四种配置的全部 40 项行为自检在两种模拟器上通过，Icarus 的三项非法参数测试通过。整核集成及布局布线后的时序验证待后续任务完成。

下一模块建议为 Data Memory（数据存储器，DMEM），按 v0.1 架构确认组合读、时钟上升沿写、字节写选通和范围检测规范后独立开发验证。指令存储器开发已完成，等待用户审核。
