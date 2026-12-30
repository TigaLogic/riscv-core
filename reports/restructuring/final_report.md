# 仓库重构与回归结论

**范围**　2026-12-29，refactor/repository-architecture 分支。起点是 0888c1d 加未提交工作树。[审计](../../docs/maintenance/repository_audit.md) · [迁移映射](../../docs/maintenance/migration_map.md) · [任务清单](task_migration_manifest.md) · [基线](baseline_summary.md) · [对比](regression_comparison.md)

## 回归结果

**目录迁移已落地，未发现新增失败。验收保留两项既有工具 FAIL，实板与 CoreMark 为 NOT RUN。** 51 条配对命令两侧均为 49 条成功、2 条退出 134。三核测试、综合和实现结果与基线一致，比较范围仅覆盖实测配置。

| 核 | 回归结果 | 板级建立 / 保持余量 |
|---|---|---|
| single_cycle | 双模拟器各 19,359 项，RV32IM 系统 271 项 | 6.25 MHz，+14.480 / +0.122 ns |
| multi_cycle | 224 个程序，127,504 次提交，911,557 拍 | 50 MHz，+0.876 / +0.088 ns |
| pipeline5 | 154 个混合依赖程序、200 个随机程序，四轮随机 815,228 次退休 | 50 MHz，+1.805 / +0.098 ns |

3,726 条镜像、轨迹和其他产物记录均匹配。26 份 VCD 去除生成日期后完全一致。独立系统和板级资源、时序与告警未见新增差异。三套位流仅生成时间不同。见[自动复核结果](verification.txt)和[完整性检查](integrity.txt)。可运行 `python3 reports/restructuring/verify.py --worktree` 复核归档和原文件映射。

## 文件与职责

| 迁移前 | 迁移后 |
|---|---|
| rtl/common，rtl/cores/rv32/{single_cycle,multi_cycle}，rv32im-pipeline/rtl | 复用原公共 IP，三种核分别位于 rtl/cores/rv32/{single_cycle,multi_cycle,pipeline5}。板顶在 fpga/pynq_z2/rtl 下按核分开 |
| labs/lab01_single_cycle、labs/lab02_multi_cycle、labs/lab03_pipeline5 接入说明和 rv32im-pipeline/docs | 前两套文档原位保留，Lab03 合入 labs/lab03_five_stage_pipeline，旧说明在 docs/import |
| 两核已有 configs、verification/cores、software/tests、scripts、fpga，流水线另有私有脚本树 | 同一工程分层下新增 pipeline5 配置、验证、程序、脚本和板级文件。入口为根 Makefile |
| build 与 rv32im-pipeline/build | 原构建树保留，流水线旧产物归入 build/legacy/pipeline5。新结果归入各核独立运行目录 |

[逐文件清单](files.tsv)覆盖 1,208 个原有路径，包括一份 Git 忽略的旧缓存。**迁移 167 个文件**，其中 86 个仅移动、81 个移动并调整路径或索引。1,034 个原位不动，7 个原位更新。没有丢失原文件，没有删除任何任务。原目录下两个接入说明的旧路径在 Git 中显示为删除，新路径未暂存。165 个流水线源文件与记录原本未跟踪，因此按原路径、目标、权限和 SHA-256 保留记录。Git 索引未变，未提交或推送。

- 全部 118 个 .sv（含 59 个生产及板级源文件）、2 个 .svh、19 个 .xdc（含历史约束）内容完全一致。测试程序、参考模型、图片、波形截图和原始验收日志均保留。先前本地整理的 19 份迁移证据原位保留，校验清单复查通过。
- 原 13 个 common 文件保持不变。流水线源表显式引用单周期 branch_unit、next_pc_logic 与多周期 control_pkg。未合并 RAM、MDU、控制器，未改接口、参数、存储器、转发停顿、FSM 或任何 HDL。
- 14 份源表改用仓库根路径。Shell 和 Tcl 调整源码、仿真、板顶、约束、波形和构建目录。流水寄存器测试改用每次独立的输出目录，避免复写历史结果。XDC 与时钟沿用原配置。原 34,995 个流水线构建文件哈希均匹配。历史工程不直接复用内部绝对路径，按新入口重建。
- 原位更新 Makefile、scripts/regression/run.sh、根双语 README、早期架构记录的入口、AGENTS.md 和 .gitignore。保留本地缓存忽略规则，移除根 AGENTS.md 的单文件忽略项以便审核。新增 pipeline5 核配置、[工程架构](../../docs/architecture/repository_architecture.md)、维护文档和本目录证据。未添加许可证条款、空核或后续 Lab。
- Lab01 的 Task 02.1 交接及全部 360 份 Lab 文件保持不变。Lab02 的 415 份文件与 13 个已列步骤保留，未推断缺号。Lab03 任务计划 SHA-256 相同，03.1–03.22 的标题、内容、顺序和状态全部保留，03.21、03.22 继续待执行。

## 验收范围与风险

三核均通过 XSim 生产顶层编译展开，原 TB 能在两种模拟器运行。Icarus 11 单独展开多周期和五级系统顶层仍在 control_pkg.sv 内触发工具断言，两次均为退出 134。保留此 FAIL。100 MHz 独立设计及部分单元综合时序仍有违例，五级系统单独布线的复位输入保持未满足。板顶在 6.25/50/50 MHz 下均已综合、布线并生成位流，配置数据一致。板级时序与独立时序分开验收。

**NOT RUN**　没有连接 PYNQ-Z2，未执行 JTAG、烧录或实机验证。历史 Lab01/02 的上板记录不计作本轮。缺 CoreMark 移植，未产生成绩。未重做全参数扫描、全部历史变异注入或官方架构合规测试。使用三核独立命令复验各套件，未再把无 CORE 的长回归整体串行跑一轮。已检查其 Make 调度展开，三核 make test 均实际执行，未实现的核和 CoreMark 入口均返回非零。

建议先审核未提交变更及迁移报告。若继续原 Lab03 计划，应在确认板卡和待测镜像后单独验收 03.21，再处理 03.22。裸顶层工具问题可另行评估 Icarus 版本。当前停在仓库整理，不启动 Lab04。
