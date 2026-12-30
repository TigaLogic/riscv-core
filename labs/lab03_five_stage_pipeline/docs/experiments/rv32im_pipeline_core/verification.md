# rv32im_pipeline_core（03.13）RV32I 整核集成与退休对比

[整核](../../../../../rtl/cores/rv32/pipeline5/core/rv32im_pipeline_core.sv) · [系统顶层](../../../../../rtl/cores/rv32/pipeline5/top/rv32im_pipeline_system.sv) · [测试平台](../../../../../verification/cores/pipeline5/tb/rv32i_pipeline_regression_tb.sv) · [对比脚本](../../../../../software/tests/pipeline5/rv32i_pipeline_regression.py) · [比较协议](../../verification/rv32i_baseline.md)

## 集成范围

rv32im_pipeline_core 连接 03.4–03.12 的五个流水级、流水控制和冲刷逻辑，未修改这些模块。两端存储器为独立的 valid/ready 请求与响应接口。rv32im_pipeline_system 加入[取指适配器](../instruction_memory_adapter/verification.md)和数据适配器，commit_ready 接高。

MDU 尚未接入。核使用 RV32I 译码器，M 编码按非法指令停机，与 Lab 02 的 ENABLE_M=0 一致。

## 验证方法

从仓库根目录运行：

```bash
bash scripts/regression/pipeline5/run_rv32i_regression.sh
```

脚本先重跑 Lab 02 的 49 个程序，确认两核镜像逐字相同，再在 Icarus 与 XSim 上运行流水线。对比脚本将流水线日志与参考模型逐条比较，并确认同一次 Lab 02 实际日志也与参考模型一致。order、pc、instr、next_pc、rd 写入、访存地址、掩码和选通字节全部严格比较，仅忽略多周期核的固定延迟。停止事件比较原因、PC、指令、有效位、地址和首尾两个数据字。

实际 RAM 端口的每次使能另存为 bus.txt，按程序顺序与参考访存序列逐项匹配，重复、缺失或错误路径访问均失败。Lab 02 没有导出总线文件，其写事件由原测试平台断言保证。

| 轮次 | 激励 |
|---|---|
| 0 | 无阻塞，与 rv32im_pipeline_system 逐拍比较退休与故障输出 |
| 1 | 取指、数据请求与响应、退休随机阻塞 |
| 2 | 数据端与退休长阻塞，取指较快 |
| 3 | 随机阻塞，运行 4–35 拍后复位并重新开始 |

- 另加 12 个流水线程序，覆盖不同距离的 RAW、load-use、load 后接分支与 JALR、错误路径 store，以及 ECALL、非法指令、访存与目标故障后的年轻 store。它们只与参考模型比较，单独计数。
- 每个程序开始前将 x1–x31 置为 X，未写寄存器的值一旦进入有效字段即失败。停机后核对全部寄存器，并检查 8 拍内无访存、退休或状态变化。
- 逐拍检查受阻请求保持、RF 写入与退休一致、stop 后无副作用、store 先写 RAM 后退休。RESET_PC=2 的独立系统检查取指错位故障。

## 对比结果

最终运行目录 build/rv32i_regression/run.BWKGteNF，退出码 0。Lab 02 基线目录 build/legacy/multi_cycle/rv32i_regression/iverilog/run.Nb2Iymyk。

- 49 个共用程序在四轮中均与参考模型和 Lab 02 一致，每轮 277 次退休、22 次 RAM 写入，覆盖 38 种助记符和 12 种分支结果。
- 12 个流水线程序四轮均通过，每轮 76 次退休、6 次 RAM 写入。
- 四轮共 1,412 次退休。Icarus 与 XSim 2024.1.1 的 trace.txt、bus.txt 逐字节相同，regression.wdb 非空。
- 第 3 轮的 61 次中途复位中，28 次复位时 MEM 或存储器适配器中仍有未完成项。

### 周期数

从释放复位到末次正常退休，各程序求和，不含停机延迟。

| 核 | 退休 | 周期 | CPI |
|---|---:|---:|---:|
| Lab 02 多周期 | 277 | 1,437 | 5.188 |
| Lab 03 流水线，无阻塞 | 277 | 573 | 2.069 |

49 个程序多数只退休数条，流水线填充占比很高，不能代表稳定吞吐。最长的 alu 程序 124 次退休用 130 拍，多周期核用 618 拍。逐程序数据见运行目录的 cycles.txt。正式性能比较留待 03.22。

## 变异检查

在临时副本中逐项注入错误，使用 Icarus 和同一对比脚本，14 项中检出 13 项。

| 注入的错误 | 结果 |
|---|---|
| 去掉 rs1 的 WB→ID 旁路 | 检出 |
| 去掉 EX/MEM 或 MEM/WB 前递（两项） | 检出 |
| 前递优先选较老值 | 检出 |
| EX 阻塞时不保存前递值 | 检出 |
| 重定向不冲刷 | 检出 |
| 故障延迟一拍 stop | 检出 |
| 不丢弃旧取指响应 | 检出 |
| 取指适配器不报错误、响应受阻时不保持（两项） | 检出 |
| 重复数据请求 | 检出 |
| store 字节掩码扩为整字 | 检出 |
| 系统顶层 RESET_PC 错误 | 检出 |
| 关闭 ID 级 load-use 检测 | 未检出，退休和周期数均不变 |

最后一项中，forwarding_unit 的 EX 级 load_wait 承担了同样的等待，因此当前 hazard_detection 在行为和性能上均为冗余。其正确性由 03.11 的单元测试覆盖。是否只保留其中一处，待时序优化时一并决定。

## 综合

`bash scripts/synthesis/pipeline5/run_rv32i_synth.sh`，运行目录 build/rv32i_synth/run.Yq1uBxTW，退出码 0。Vivado 2024.1.1，xc7z020clg400-1，独立综合，10 ns 时钟，端口延迟设为 0。

| 顶层 | LUT | FF | BRAM | DSP | 综合后 WNS |
|---|---:|---:|---:|---:|---:|
| instruction_memory_adapter | 11 | 2 | 0.5 | 0 | +5.565 ns |
| rv32im_pipeline_core | 1,518（96 个存储 LUT） | 1,002 | 0 | 0 | −5.014 ns |
| rv32im_pipeline_system | 1,524（96 个存储 LUT） | 1,005 | 8.5 | 0 | **−3.953 ns** |

三个顶层均无错误、严重警告、锁存器或 LUTLP-1 组合环路。指令镜像仅 397 字，Vivado 将 32 KiB ROM 化简为一个 RAMB18E1，实际使用大镜像时 BRAM 会增加。

**10 ns 目标未满足。** 系统最差路径 13.426 ns、18 级逻辑，约对应 72 MHz。核的最差路径终点是 imem_req_valid 输出端口，趋势相同。路径为：

```text
EX/MEM → 前递命中与选择 → 分支比较 → redirect_valid → 冲刷与 IF/ID ready → 取指请求 → IMEM 使能
```

重定向当拍 fetch_stage 用 redirect_valid 屏蔽请求，分支结果因此在同一拍内到达指令存储器。以上为布局前估计。独立综合未设 HD.CLK_SRC，保持时间结果不作结论。

### 50 MHz 布线预查

当前目标改为 50 MHz。对相同 RTL 和镜像，按 Lab 02 的独立布线流程（opt、place、phys_opt、route，HD.CLK_SRC 设为 BUFGCTRL_X0Y0）以 20 ns 布线一次。使用临时脚本，脚本与报告保存在 build/route_50mhz_preview。正式流程在 03.20 建立。

| 检查 | 结果 |
|---|---|
| 建立 | 通过，WNS +1.893 ns，TNS 0。最差路径 17.382 ns，16 级逻辑，由 MEM/WB 到取指 PC 存储的写使能 |
| 保持，寄存器之间 | 通过，最差 +0.055 ns |
| 保持，含端口 | 27 个违例，最差 −0.936 ns，全部从 rst_n 输入端口出发 |
| 组合环路 | 无 |

rst_n 的违例来自独立布线将输入延迟设为 0，需在板级同步复位下复查，不能视为已满足。乘除法接入后建立余量可能继续减少。

## 调试记录

- Icarus 11 对含包限定类型的端口或内部声明在部分层次下触发断言崩溃，Lab 02 系统单独作顶层时同样崩溃。整核内部改为显式导入三个载荷类型。
- Icarus 11 不对 && 短路求值，导致测试平台多读镜像文件，改为嵌套 if。
- Vivado 的 close_design 删除了工作目录中的镜像，首次综合在系统顶层失败。现为每个顶层使用独立副本。

## 局限

- 未覆盖长程序、随机指令流和全部冒险组合，见 [03.17](../rv32im_hazard_regression/verification.md) 与 [03.18](../rv32im_random_regression/verification.md) 记录。
- 仅做过一次 50 MHz 独立布线，未做板级实现和板测。100 MHz 尚不可行。
