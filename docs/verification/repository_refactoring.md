# 目录迁移验证报告

基线为 `0888c1dbb5659aab1a58d52eadf3ece225b89b72` 加本地工作区。使用 Icarus 11.0、Vivado 和 XSim 2024.1.1，PYNQ-Z2，xc7z020clg400-1。记录对应 refactor/repository-architecture 工作树。迁移关系、源文件依赖及复现方法见[架构文档](../development/repository_architecture.md)。

2026-12-30 改写合并提交标题后，基线提交 `0888c1dbb5659aab1a58d52eadf3ece225b89b72` 对应现在的 `fe1a7ebecae81a37a4d2a30c3d454bfb96dd7b4c`（v0.2.0），文件内容不变。仓库文档和原始记录中的旧哈希保持原样。

## 使用正式路径的复验

移除兼容链接前后，两个核均执行 Icarus 回归。Lab 01 的 PASS、TRACE 和检查输出逐行一致。Lab 02 采用同一份外部套件执行完整回归，224 个程序的 trace.txt 和 comparison.log 分别与本轮整理前逐字节一致。两个核均经过 XSim 整核自检、Vivado 独立综合与完整板级实现。复验的时序和资源用量与下表相同。下方 migration_evidence 目录保留首次迁移的原始记录。

| 板级实现 | 输出目录（相对 build/pynq_z2） | 新位流 SHA-256 |
|---|---|---|
| single_cycle | `single_cycle/impl.b5MbvMtP/pynq_z2/implementation/run.6.25MHz.w7SR4DOS` | `34c01b09eee80927dd90afb09bbb832cc2459d606676bc09bef21f9c8b0c569d` |
| multi_cycle | `multi_cycle/impl.THjNOAY4/pynq_z2/implementation/run.50MHz.aHX38pp6` | `f6c0cb0761623d3788e411d173b43465fdcae660c4b90904dded6ff54c8622e7` |

每次构建在输出目录生成 config.txt、inputs.sha256、artifacts.sha256 与 console.txt。Lab 02 路由网表的上电、按键重启两项自检通过。未重新上板。

两个系统顶层均由 xvlog 和 xelab 独立编译展开。附加检查中，Icarus 11.0 单独以 rv32im_multicycle_system 作为顶层执行 -tnull 时，在 control_pkg.sv 第 69 行触发 elab_type.cc:86 内部断言，退出码 134。迁移前的隔离副本同样可复现。以 rv32im_integration_tb 和 rv32im_multicycle_system_tb 为顶层均能展开。

已有流水线工作区仅检查受路径影响的源表及 Icarus 取指、译码（两种 ENABLE_M）和执行级测试。正式 Lab 03 仍待接入。

## 首次迁移的实际仿真


在迁移前的独立副本中逐项执行原脚本。迁移后从根目录调用 Make，保留原测试平台的所有判定条件。两个核的 sim、regression、synth、impl 最终均以退出码 0 完成。

| 检查 | Lab 01 | Lab 02 |
|---|---|---|
| Icarus 模块与集成 | 15 个脚本，含 RV32I 232 项、RV32IM 271 项与无效参数拒绝检查 | 14 个单元/集成入口，另跑寄存器堆、ALU、立即数生成器共 2,853 项 |
| Icarus 板级行为 | 27 项，195 次提交及故障注入 | 45 项，969 次提交及故障注入 |
| Icarus 与 XSim 整核冒烟 | 271 项 | 21 次提交、306 周期、16 条 M、EBREAK |
| RV32I 独立程序 | RV32I 系统测试 | 49 个程序，277 次提交 |
| RV32IM 程序 | 既有 RV32IM 整核场景 | 78 个定向 + 100 个随机 + 46 个 riscv-tests，共 127,504 次提交 |

Lab 01 迁移前后 19,409 行 PASS/检查标记逐行一致，包含分项汇总与拒绝检查。Lab 02 默认 178 个程序和带外部套件的 224 个程序分别比对，迁移前后的 trace.txt 与 comparison.log 在各自配置下逐字节相同。224 个程序的 trace SHA-256 为 `bb391513e5f6d124c1c7e6dc8cc706632a62a8fffd5d36d0af39e86de86b6b97`。[覆盖与比较结果](migration_evidence/multi_cycle/comparison.txt) · [外部套件版本](migration_evidence/multi_cycle/suite.txt)。仅覆盖现有适配的 rv32ui 和 rv32um 子集。

## 重新综合与板级实现

| Vivado 设计 | 约束 | LUT / FF / BRAM Tile / DSP | 建立 / 保持余量 (ns) |
|---|---|---|---|
| rv32im_system_top 独立综合 | 125 ns | 2896 / 140 / 0 / 4 | +12.339 / +0.283 |
| rv32im_multicycle_system OOC | 10 ns | 1623 / 726 / 14 / 4 | −7.780 / +0.090 |
| [pynq_z2_top](migration_evidence/single_cycle/implementation_result.txt) | 6.25 MHz | [2760 / 97 / 0 / 4](migration_evidence/single_cycle/utilization.rpt) | [+14.480 / +0.122](migration_evidence/single_cycle/timing_summary.rpt) |
| [pynq_z2_multicycle_top](migration_evidence/multi_cycle/implementation_result.txt) | 50 MHz | [1506 / 664 / 16 / 4](migration_evidence/multi_cycle/utilization.rpt) | [+0.876 / +0.088](migration_evidence/multi_cycle/timing.rpt) |

Lab 01 独立综合使用 rv32im_core_test.hex。Lab 02 分别综合 multicycle_mdu、核和系统，系统使用 smoke 镜像。三个目标均通过综合和组合环检查，100 MHz 的 OOC 系统未收敛。Vivado 提示 OOC 时钟缺少 HD.CLK_SRC、乘法高位被裁剪，单周期有未使用端口和 DMEM RAM 推断提示。实现中还有 DSP 流水建议、时钟 IP 属性与 PS7 提示。两套板级实现 DRC 错误和严重警告为 0，均使用各自的 pynq_z2_self_test，Lab 02 [布线后功能网表](migration_evidence/multi_cycle/simulation.txt)通过上电及复位重启检查。

[Lab 01 位流哈希](migration_evidence/single_cycle/bitstream.sha256) · [Lab 02 位流哈希](migration_evidence/multi_cycle/bitstream.sha256) · [源记录与归档映射](migration_evidence/sources.txt) · [证据 SHA-256](migration_evidence/evidence.sha256)。两个实现目录中分别核对 40 和 43 个生成文件的哈希。复查归档可在 migration_evidence 下运行 `sha256sum -c evidence.sha256`。位流、网表、完整控制台和波形保留在本地 build。

## 失败、修复和边界

- 首轮 Lab 02 综合因 Tcl Store 无写权限被原脚本的严重警告检查拒绝。把 XILINX_LOCAL_USER_DATA 指向该次构建后重跑通过。首轮运行时修改了调度脚本，引发退出时变量未绑定。固定版本后重新跑完整回归和实现，以上只取成功重跑的产物。
- 沙箱内 XSim 编译和展开成功，启动快照时报告 Tcl 异常。两套整核仿真及 Lab 02 布线网表在获准的沙箱外环境重跑通过。Icarus 提示窗口测试中的过程连续赋值仅在执行赋值时求一次右值，五个配置均完成比较。
- 两份生产源清单分别含 19 和 23 个独立编译单元。RTL、测试平台、XDC、程序和旧原始报告已与原始版本逐字节核对。新板级工程成功加载 XDC、时钟 IP 和 ROM。未来核和两个 CoreMark 入口均验证为非零退出。
- 本次没有烧录或测试实板，既有板测见 [Lab 01](../../labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md) 与 [Lab 02](../../labs/lab02_multi_cycle/docs/experiments/pynq_z2_multicycle_top/verification.md)。未重跑全部 XSim 单元和历史参数扫描，CoreMark、正式架构合规测试及流水线资格评估待开展。
