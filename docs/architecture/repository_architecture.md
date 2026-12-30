# 仓库架构与开发边界

## Lab、CPU 与公共 IP

Lab 记录学习、实现与验收的过程。一个 Lab 可以验证多个 CPU，一个 CPU 可以跨多个 Lab 迭代。Lab 的历史结果随当时设计和配置归档。生产核有独立的配置、兼容性约定与版本周期，Lab11 的验收不冻结生产核。embedded、high_performance、production 和 RV64 均为规划，出现真实实现再创建目录。RV32 与 RV64 的微架构分别实现。

按 Lab01 单周期、02 多周期、03 五级流水线、04 CSR/陷阱/中断、05 PMP/特权、06 ISA 扩展、07 Cache、08 AXI、09 分支预测、10 非阻塞执行、11 调试/RTOS/核集成顺序推进。完成 Lab08 后启动 Phase 3 和魔塔 SoC 集成，继续依次验证 09–11。每个阶段须独立审核。现阶段只维护前三核，Lab03 [任务表](../../labs/lab03_five_stage_pipeline/docs/architecture/task_plan.md)中的 [03.21 实板验收](../../labs/lab03_five_stage_pipeline/docs/experiments/pynq_z2_pipeline_top/hardware_2026-12-29/verification.md)已通过，[03.22 三核 CoreMark RTL 仿真](../../reports/coremark/README.md)已通过。

## 依赖与所有权

| 范围 | 约定 |
|---|---|
| [rtl/common](../../rtl/common/) | 包、ALU、译码、立即数、PC、寄存器堆、LSU 和同步存储器。先验证接口、参数、握手、复位、使能、冲突和读写延迟。行为相似无法证明等价时分开维护 |
| [single_cycle](../../configs/single_cycle/rtl.f) | rv32im_system_top 包含 rv32im_core、异步读存储器，组合 MDU。保留早期取指和 RV32I 对照入口 |
| [multi_cycle](../../configs/multi_cycle/rtl.f) | rv32im_multicycle_system 包含 FSM、数据通路、同步存储器、DSP 乘法和迭代除法 |
| [pipeline5](../../configs/pipeline5/rtl.f) | rv32im_pipeline_system 连接存储器适配器和五级核。由流水控制管理四个槽、前递、等待、冲刷和阻塞 MDU |
| [verification/cores](../../verification/cores/) | TB、断言、数据、参考模型。仿真时单独加入 TB 和断言目录，综合不读验证 HDL |
| [software](../../software/) | tests 按核保存汇编、镜像、预期值与 Python 生成器，tools 保存程序构建脚本。保留生成器与其参考模型依赖 |
| [fpga/pynq_z2](../../fpga/pynq_z2/) | 独立板顶与脚本，时钟 IP 在构建中生成。Lab03 使用 Lab02 的 XDC 和自检源程序，板顶分别维护 |
| [labs](../../labs/) | 双语手册、架构、规范、阶段实验与验收证据。旧记录中的资源数字对应当时版本 |
| docs、reports、build | 跨核规则、可审查的实验报告、本地生成物分别保存。完整工程、位流、缓存与波形留在忽略的 build |

流水线延续现有直接依赖。单周期的 [branch_unit](../../rtl/cores/rv32/single_cycle/core/branch_unit.sv) 与 [next_pc_logic](../../rtl/cores/rv32/single_cycle/core/next_pc_logic.sv) 提供组合逻辑。多周期 [control_pkg](../../rtl/cores/rv32/multi_cycle/core/control_pkg.sv) 提供同步存储器参数、故障及退休类型，先于使用者编译。流水线比较器还使用 Lab02 [模型](../../verification/cores/multi_cycle/reference/rv32im.py)和[程序](../../software/tests/multi_cycle/)。这些显式依赖无需引入另一个整核。禁止把组合 MDU、迭代 MDU、弹性流水 MDU 或异步和同步 RAM 混为一套。

## 构建与验证规则

每核维护 configs 下的 core.sh 和 rtl.f。源表相对于仓库根，按依赖排序，禁止递归收集所有 RTL。主入口为 [Makefile](../../Makefile) 和[调度脚本](../../scripts/regression/run.sh)。从仓库根执行 make help，各脚本从自身定位源码。Make 每次建立独立目录，保存 config.txt、inputs.sha256、artifacts.sha256 与 console.txt。前两个核可选模拟器。流水线使用原双模拟器自检，make test 运行 66 个系统程序，完整回归会执行模块综合，需要 Vivado。

硬件平台为 PYNQ-Z2 xc7z020clg400-1。输入 125 MHz，Lab01 板顶 6.25 MHz，Lab02/03 板顶 50 MHz。独立综合频率与板级时钟分开报告。实现后核对时钟、DRC、setup/hold、位流哈希和已有网表检查，再单独安排硬件验证。记录版本、镜像、随机种子、退出码、警告和失败。没有上板或完整基准时不得引用历史结果作为当次验证。

新增模块先完成规范、独立仿真和可用综合，再更新依赖者回归、双语索引与证据。迁移不能改变参数、指令语义、时序、控制或预期值。保留未提交工作，提交、推送和烧录须单独授权。见[迁移关系](../maintenance/migration_map.md)和[原双核设计记录](../development/repository_architecture.md)。
