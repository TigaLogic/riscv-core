[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 03 — RV32IM 五级流水线

**当前进度**　03.1–03.22 已完成。03.21 通过 50 MHz 实板自检，03.22 通过 CoreMark RTL 仿真。下文各节记录当时状态。见[任务清单](../../reports/restructuring/task_migration_manifest.md)与[接入前说明](docs/import/README.zh-CN.md)。

目标为 PYNQ-Z2 上的单发射顺序 IF/ID/EX/MEM/WB 核，采用独立同步指令和数据存储器及阻塞式 MDU。当前目标频率 50 MHz，功能全部完成后再在微架构不变的前提下向 100 MHz 优化。03.1–03.2 已完成设计，03.3 提供通用单槽弹性寄存器。03.13 已集成 RV32I 整核，03.16 已接入 MDU。

[架构规范](docs/architecture/rv32im_pipeline_core.md) · [复用矩阵与计划](docs/architecture/task_plan.md) · [验证记录](docs/experiments/pipeline_register/verification.md)

[pipeline_register](../../rtl/cores/rv32/pipeline5/core/pipeline/pipeline_register.sv) 的 WIDTH 默认 64 位。valid 和 ready 同时有效时在上升沿传输。同步低有效 rst_n 或 flush 取消两侧握手并清空占用位。输出受阻时保持数据，出队同拍可替换。

将 Icarus 和 Vivado 2024.1.1 加入 PATH 后从仓库根目录运行。

```bash
bash scripts/simulation/pipeline5/run_pipeline_register.sh
```

双模拟器均通过 1,024 周期自检。xc7z020clg400-1 独立综合使用 4 LUT、65 FF、0 BRAM、0 DSP。时序、板测与基准验证待执行。

## 03.4 取指级

[fetch_stage](../../rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv) 默认从 RESET_PC=0 取指。两项容量覆盖在途和已缓存指令。按序返回的响应与请求 PC 配对，重定向丢弃旧路径。两种模拟器均通过 2,048 周期自检，交付 711 项。xc7z020clg400-1 独立综合使用 153 LUT、75 FF、0 BRAM、0 DSP。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_fetch_stage.sh`。[接口、时序与实测记录](docs/experiments/fetch_stage/verification.md) · [Lab 02 RV32I 基线与跨核比较规则](docs/verification/rv32i_baseline.md)

## 03.5 译码与寄存器堆

[decode_stage](../../rtl/cores/rv32/pipeline5/core/decode/decode_stage.sv) 复用 RV32I 译码器、立即数生成器和寄存器堆，输出 [ID/EX 载荷](../../rtl/cores/rv32/pipeline5/core/decode/decode_pkg.sv)。两个读口分别旁路同拍退休的非零目的寄存器。读 x0 恒为零，写 x0 无效。阻塞与冲刷时允许较老 WB 提交，复位禁写。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_decode_stage.sh`。Icarus 与 XSim 各通过 131,072 组编码及定向自检。xc7z020clg400-1 独立综合使用 228 LUT（含 48 个存储 LUT）、0 FF、0 BRAM、0 DSP。[接口与验证记录](docs/experiments/decode_stage/verification.md)

## 03.6 执行级

[execute_stage](../../rtl/cores/rv32/pipeline5/core/execute/execute_stage.sv) 选择 ALU 操作数、解析分支和跳转并检查目标及数据地址对齐。仅在下游接收正常采用的控制转移时重定向。故障随 [EX/MEM 载荷](../../rtl/cores/rv32/pipeline5/core/execute/execute_pkg.sv) 传递，禁止访存与寄存器写入。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_execute_stage.sh`。Icarus 与 XSim 各通过 91 组向量及附加检查。xc7z020clg400-1 独立综合使用 760 LUT、58 CARRY4、0 FF、0 BRAM、0 DSP。[接口与验证记录](docs/experiments/execute_stage/verification.md)

## 03.7 访存级与 LSU

[memory_stage](../../rtl/cores/rv32/pipeline5/core/memory/memory_stage.sv) 复用 Lab 01 LSU，[data_memory_adapter](../../rtl/cores/rv32/pipeline5/memory/data_memory_adapter.sv) 连接 Lab 02 同步 RAM。两端 DMEM_BASE 默认 0x10000，DMEM_ADDR_WIDTH 默认 13（8192 字）。请求按字节寻址，握手后等待一次同步读返回或写确认，下游受阻时保持 [MEM/WB 载荷](../../rtl/cores/rv32/pipeline5/core/memory/memory_pkg.sv)。错位或越界访问禁止发出请求。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_memory_stage.sh`。Icarus 和 XSim 各通过默认窗口 173 次正常访存及 20 次故障检查，79 次 store 对应 79 次实际写入。Icarus 另通过高地址窗口。xc7z020clg400-1 独立综合中，MEM 使用 204 LUT、1 FF，含 32 KiB RAM 的适配器使用 4 LUT、1 FF、8 RAMB36E1，两者均为 0 DSP。整核时序待验证。[接口与验证记录](docs/experiments/memory_stage/verification.md)

## 03.8 写回级与退休

[writeback_stage](../../rtl/cores/rv32/pipeline5/core/writeback/writeback_stage.sv) 在正常握手时退休，64 位序号从零开始。仅非零目的寄存器的有效写事件驱动 RF 和 ID 旁路。故障到达时置 stop，接收后保持首次故障记录至复位。无外部阻塞时 commit_ready 接高。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_writeback_stage.sh`。Icarus 和 XSim 各核对 18 次正常退休、15 次 RF 写入、10 次故障停止。xc7z020clg400-1 独立综合使用 126 LUT、166 FF、16 CARRY4、0 BRAM、0 DSP。整核时序待验证。[接口与验证记录](docs/experiments/writeback_stage/verification.md)

## 03.9 流水线有效位与控制

[pipeline_control](../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) 管理四个弹性槽。id_hold、ex_hold 局部阻塞消费。WB 的 stop 同拍取消三个年轻槽，保留 MEM/WB 故障直到 WB 接收，禁止年轻 store 发出请求。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_pipeline_control.sh`。Icarus 和 XSim 各通过六次故障与年轻 store 同拍碰撞，年轻请求和实际写入均为零。随机背压段各退休 257 条，125 次请求、86 次写入。xc7z020clg400-1 独立综合使用 12 LUT、725 FF、0 BRAM、0 DSP。[接口与验证记录](docs/experiments/pipeline_control/verification.md)

## 03.10 数据前递

[forwarding_unit](../../rtl/cores/rv32/pipeline5/core/control/forwarding_unit.sv) 接入 [pipeline_control](../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv)。两个源分别优先选 EX/MEM，其次选 MEM/WB。同名 load 阻止使用较老值。EX 受阻时独立保存两路已就绪值，消费、停止或复位时清空有效位。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_forwarding_unit.sh` 和 `bash scripts/simulation/pipeline5/run_pipeline_control.sh`。Icarus 和 XSim 各通过 8,220 项单元检查及级间回归。xc7z020clg400-1 独立综合中，前递单元使用 184 LUT、66 FF，含四槽的流水控制使用 130 LUT、791 FF，两者均为 0 BRAM、0 DSP。整核时序待验证。[接口、时序与验证记录](docs/experiments/forwarding_unit/verification.md)

## 03.11 ID 级冒险检测

[hazard_detection](../../rtl/cores/rv32/pipeline5/core/control/hazard_detection.sv) 按实际使用的源和最新非零写者判断 load-use。消费者保持在 IF/ID，load 正常进入 MEM/WB 的同沿即可进入 ID/EX，下一拍使用 WB 前递。未使用的立即数字段和 x0 不触发此等待。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_hazard_detection.sh` 和 `bash scripts/simulation/pipeline5/run_pipeline_control.sh`。Icarus 与 XSim 各通过 262,144 组控制与寄存器组合、22 例译码和级间回归。xc7z020clg400-1 独立综合中，检测器使用 16 LUT、0 FF，含检测器的流水控制共用 146 LUT、791 FF，均为 0 BRAM、0 DSP。整核时序待验证。[握手时序与验证记录](docs/experiments/hazard_detection/verification.md)

## 03.12 跳转与分支冲刷

[branch_flush](../../rtl/cores/rv32/pipeline5/core/control/branch_flush.sv) 在 EX 重定向当拍清空 IF/ID 并禁止年轻指令进入 ID/EX，重定向指令自身继续推进。MEM 或 WB 中较老的故障优先，取消 EX 中的年轻跳转。指令存储器次拍返回且无背压时，重定向产生 4 个空拍。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_branch_flush.sh`。Icarus 与 XSim 各通过 24 个场景，含 100 次重定向、352 次退休和 44 次 RAM 写入，错误路径无寄存器或存储器副作用。xc7z020clg400-1 独立综合使用 5 LUT、0 FF、0 BRAM、0 DSP。整核时序待验证。[冲刷规则、时序与验证记录](docs/experiments/branch_flush/verification.md)

## 03.13 RV32I 整核集成

[rv32im_pipeline_core](../../rtl/cores/rv32/pipeline5/core/rv32im_pipeline_core.sv) 连接全部流水级，[rv32im_pipeline_system](../../rtl/cores/rv32/pipeline5/top/rv32im_pipeline_system.sv) 加入[取指适配器](../../rtl/cores/rv32/pipeline5/memory/instruction_memory_adapter.sv)和数据适配器，默认各 32 KiB。此时仅支持 RV32I，M 编码按非法指令停机。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_instruction_memory_adapter.sh`、`bash scripts/regression/pipeline5/run_rv32i_regression.sh` 和 `bash scripts/synthesis/pipeline5/run_rv32i_synth.sh`。回归需要 riscv64-unknown-elf 工具链。Lab 02 的 49 个程序在无阻塞、两种随机阻塞和中途复位下，退休与实际 RAM 访问均与参考模型及多周期核一致，Icarus 与 XSim 日志相同。无阻塞时 277 次退休用 573 拍，多周期核用 1,437 拍。

系统独立综合使用 1,524 LUT、1,005 FF、8.5 BRAM、0 DSP。综合后 10 ns WNS 为 −3.953 ns，**尚未达到 100 MHz**，关键路径为前递、分支比较到取指请求。[对比方法、结果与关键路径](docs/experiments/rv32im_pipeline_core/verification.md) · [取指适配器记录](docs/experiments/instruction_memory_adapter/verification.md)

同一系统在 50 MHz 独立布线后建立余量为 +1.893 ns，寄存器间保持通过。rst_n 输入端口仍有保持违例，待板级同步复位下复查。

## 03.14 弹性乘法器

[multiplier_pipelined](../../rtl/cores/rv32/pipeline5/core/mdu/multiplier_pipelined.sv) 以三级弹性流水计算 MUL、MULH、MULHSU 和 MULHU，每拍可接受一笔，畅通时第三个沿可取走结果。受阻时保存三笔，flush 或复位取消全部在途运算。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_multiplier_pipelined.sh`。Icarus 与 XSim 各通过 400 组连续边界运算及 8,000 拍随机流量。xc7z020clg400-1 独立综合使用 4 DSP、76 LUT、37 FF、0 BRAM，10 ns 下 WNS +3.056 ns。[接口、时序与验证记录](docs/experiments/multiplier_pipelined/verification.md)

## 03.15 恢复除法器

[divider_restoring](../../rtl/cores/rv32/pipeline5/core/mdu/divider_restoring.sv) 计算 DIV、DIVU、REM 和 REMU，参数 STEPS 设定每拍产生 1、2 或 4 个商位，默认 1。普通运算在接受后第 35、19 或 11 个沿可取走结果，除零为第 2 个沿。结果受阻时保持，flush 或复位取消运算。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_divider_restoring.sh`。Icarus 与 XSim 在三种配置下均通过边界、除零、溢出、逐拍取消和 60,000 拍随机流量检查。xc7z020clg400-1 独立综合分别使用 301、350、448 LUT，各 140 FF，0 BRAM、0 DSP。三种配置均满足 20 ns，STEPS=4 不满足 10 ns（WNS −1.957 ns）。整核使用 STEPS=2。[接口、配置对比与验证记录](docs/experiments/divider_restoring/verification.md)

## 03.16 MDU 接入

[execution_control](../../rtl/cores/rv32/pipeline5/core/control/execution_control.sv) 让 M 指令停在 EX，只向 [pipeline_mdu](../../rtl/cores/rv32/pipeline5/core/mdu/pipeline_mdu.sv) 发一次请求，结果可取时进入 EX/MEM。等待期间 MEM 和 WB 继续排空。无阻塞时乘法占用 EX 4 拍，除法 20 拍（每拍 2 步，接受后第 19 个沿出结果），除零 3 拍。整核与系统的 ENABLE_M 默认 0，设为 1 启用 M 指令。DIV_STEPS 默认 2。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_pipeline_mdu.sh`、`bash scripts/simulation/pipeline5/run_execution_control.sh`、`bash scripts/regression/pipeline5/run_rv32im_mdu.sh` 和 `bash scripts/synthesis/pipeline5/run_rv32im_synth.sh`。66 个程序（含 14 个 M 程序）在四种激励下的 2,436 次退休与参考模型一致，Icarus 与 XSim 日志相同。RV32I 回归的拍数不变。

启用 M 的系统在 50 MHz 独立布线后使用 1,873 LUT、1,184 FF、9 BRAM、4 DSP，建立余量 +1.399 ns，寄存器间保持通过，rst_n 输入端口仍有保持违例。综合后 10 ns WNS 为 −4.087 ns，**100 MHz 仍未满足**。尚未板测。[时序、检查与布线记录](docs/experiments/execution_control/verification.md)

## 03.17 RV32IM 混合依赖回归

从仓库根目录运行 `bash scripts/regression/pipeline5/run_rv32im_hazards.sh`。加 `--suite /path/to/riscv-tests` 时另跑 46 个 riscv-tests 程序。

包含 riscv-tests 时共 154 个程序，在四种激励下的 132,532 次退休与参考模型一致，Icarus 与 XSim 日志相同。退休流覆盖了全部 2,098 种依赖组合，包括 ALU、load、乘法、除法、除零和链接值在距离 1–4 上供给各类消费者。46 个 riscv-tests 无阻塞时用 16,061 拍，多周期核的历史记录为 63,181 拍。本步未改 RTL。随机指令流见 03.18。[程序、覆盖与变异检查记录](docs/experiments/rv32im_hazard_regression/verification.md)

## 03.18 随机差分、断言与 RAM 写事件

从仓库根目录运行 `bash scripts/regression/pipeline5/run_rv32im_random.sh`，约 10 分钟。默认运行 Lab 02 的 100 个随机种子和 100 个偏重冒险的新种子，可用 `--first` 和 `--seeds` 选择。

四种激励下的 815,228 次退休、全部 RAM 访问和最终数据存储器均与参考模型一致，Icarus 与 XSim 日志相同。[断言](../../verification/cores/pipeline5/assertions/pipeline_checks.svh)检查流水槽、取指与退休顺序、EX 实际使用的操作数和故障取消，所有整核回归均启用。59,190 次实际 RAM 写与退休 store 逐一对应，存储阵列在每次写后和停机后核对。Lab 02 的 100 个种子无阻塞时用 320,131 拍，多周期核的历史记录为 843,280 拍。本步未改 RTL，尚未板测。[程序、断言与变异检查记录](docs/experiments/rv32im_random_regression/verification.md)

## 03.19 XSim 波形与首个失配定位

从仓库根目录运行 `bash scripts/regression/pipeline5/run_rv32im_waves.sh`，生成七类波形：连续流动、前递、load-use、重定向、MDU、背压和故障停机。每类保存 WDB、WCFG、VCD 和图片，并逐拍检查时序。

回归失败时运行 `bash scripts/regression/pipeline5/locate_first_mismatch.sh RUN_DIR`。脚本给出首条出错的指令、错误字段和源寄存器的写者，再以相同阻塞在两个仿真器中单独重放该程序，并保存带标记的 XSim 波形。6 种注入错误均能定位并复现。本步未改 RTL，尚未板测。[波形、定位与检查记录](docs/experiments/rv32im_waveforms/verification.md)

## 03.20 PYNQ-Z2 50 MHz 实现

[pynq_z2_pipeline_top](../../fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv) 为系统加上时钟、按键复位和 LED，引脚与自检程序和多周期核相同。从仓库根目录运行 `bash fpga/pynq_z2/scripts/pipeline5/run_pynq_z2_impl.sh 50` 完成综合、布线、检查和网表自检，不会烧录。

板级布线满足 50 MHz，建立余量 +1.805 ns，保持余量 +0.098 ns，DRC 无错误或严重警告。使用 1,830 LUT、797 FF、16 BRAM、4 DSP。独立布线时的 rst_n 保持违例未在板级出现。自检仿真用 690 拍，多周期核为 1,868 拍。最差路径仍由前递、分支比较到取指，**100 MHz 仍未满足**，[规范](docs/specifications/pynq_z2_pipeline_top.md) · [实现与路径记录](docs/experiments/pynq_z2_pipeline_top/verification.md)

## 03.21 PYNQ-Z2 实板验证

2026-12-29，使用 Vivado 2024.1.1 将 50 MHz 自检位流通过 JTAG 下载到一块 PYNQ-Z2 的 PL。DONE 和 EOS 均为 1，CRC 错误为 0。用户确认下载后仅 LD3 和 LD1 亮，按住 BTN0 四灯全灭，松开后 LD3 和 LD1 恢复。自检和按键重启通过（1010 → 0000 → 1010）。[实板记录与日志](docs/experiments/pynq_z2_pipeline_top/hardware_2026-12-29/verification.md)

## 03.22 CoreMark 与除法微基准

`make coremark CORE=pipeline5` 默认使用 DIV_STEPS=2。运行 `make coremark` 比较三核及流水线的 1、2、4 步配置。两组种子均通过 10 秒和 CRC 检查。流水线性能组每次迭代约 596,174 拍，按 50 MHz 折算为 83.87 次/秒，CPI 为 1.925。计时区间没有除法指令，三种配置结果一致。独立微基准的 256 条除法和求余指令连同循环检查分别耗时 9,853、5,757、3,709 拍。本次仅做 RTL 仿真。[复现命令与原始结果](../../reports/coremark/README.md)
