# execution_control 与 pipeline_mdu（03.16）乘除法接入

[执行控制](../../../../../rtl/cores/rv32/pipeline5/core/control/execution_control.sv) · [MDU](../../../../../rtl/cores/rv32/pipeline5/core/mdu/pipeline_mdu.sv) · [控制自检](../../../../../verification/cores/pipeline5/tb/execution_control_tb.sv) · [MDU 自检](../../../../../verification/cores/pipeline5/tb/pipeline_mdu_tb.sv) · [整核程序与对比](../../../../../software/tests/pipeline5/rv32im_pipeline_mdu.py)

## 接口与时序

execution_control 位于 ID/EX 槽与组合执行级之间，内部只有一个状态位 issued。

- M 指令留在 ID/EX，直到结果进入 EX/MEM。其他指令直接通过，不增加周期。
- 源操作数经前递就绪且未被取消时发出请求。请求握手后 issued 置位，不再重复发出。
- 结果返回且 EX/MEM 可接收的同一沿，结果写入 EX/MEM，ID/EX 释放，issued 清零。EX/MEM 受阻时由 MDU 保持结果。
- 等待期间 ID/EX 向 EX/MEM 送气泡，MEM、WB 中的更老指令照常退休和访存。
- cancel_ex 或复位取消请求和在途运算。

pipeline_mdu 按 funct3 最高位把请求送往乘法器或除法器。调用者保证同时至多一笔在途，因此两个结果直接合并，无需排序。

| 运算 | 接受至可取走的沿数 | 无阻塞时占用 EX |
|---|---:|---:|
| 乘法 | 3 | 4 拍 |
| 除法、取余（每拍 2 步） | 19 | 20 拍 |
| 除零 | 2 | 3 拍 |

## 配置

- ENABLE_M 默认沿用 Lab 02 control_pkg 的 0。此时 M 编码为非法指令，不生成 MDU。整核和系统顶层设为 1 时启用。
- DIV_STEPS 在整核、系统和 pipeline_mdu 中默认为 2，按 03.15 的对比确定。divider_restoring 自身默认值仍为 1。
- decode_stage 改用 Lab 01 的 rv32im_instruction_decoder，ID/EX 载荷新增 mdu_en，运算类型取自已有的 funct3。

## 验证

从仓库根目录运行：

```bash
bash scripts/simulation/pipeline5/run_pipeline_mdu.sh
bash scripts/simulation/pipeline5/run_execution_control.sh
bash scripts/regression/pipeline5/run_rv32im_mdu.sh
```

三个脚本退出码均为 0，Icarus 与 XSim 2024.1.1 计数一致，WDB 非空。

| 检查 | 运行目录（build/ 下） | 结果 |
|---|---|---|
| pipeline_mdu | pipeline_mdu/run.mCbyM4CL | 4,512 笔完成、51 笔取消。八种运算各 64 组边界，4,000 组随机，逐沿核对延迟，结果最多受阻 3 拍 |
| execution_control | execution_control/run.jdtgF3BW | 40,000 拍随机流量，MDU 延迟和各级阻塞随机。6,823 条指令，其中 2,605 条 M，2,759 次请求，154 次在途取消 |
| 整核 | rv32im_mdu/run.uEzj773y | 66 个程序 × 4 轮，2,436 次退休，与 Lab 02 的 RV32IM 参考模型一致，两个仿真器的日志逐字节相同 |

整核沿用 03.13 的四轮激励：无阻塞、两种随机阻塞、中途复位。程序包括 Lab 02 的 RV32I 程序（去掉启用 M 后变为合法的编码）和 14 个 M 程序。M 程序覆盖八条指令的边界值、连续依赖、写 x0、与 load/store 互相依赖、分支与 JALR 错误路径上的 M 指令，以及故障前后的 M 指令。

测试平台在整核内逐拍检查：

- 每条退休的 M 指令恰好对应一次请求。四轮共 545 次，包含复位前发出的请求。
- 从接受到结果有效的沿数固定为 3、19 或 2。等待期间 ID/EX 中的指令不变，EX 不送出有效指令。
- 请求发出后不会再被较老故障取消。
- 后端排空：MDU 忙的 5,299 拍内，更老指令退休 492 次，RAM 访问 11 次。
- 复位打断在途运算 4 次，之后重新执行结果正确。

无阻塞轮中，14 个 M 程序 259 次退休用 1,659 拍。

### 回归

译码器与 ID/EX 载荷有改动，因此重跑了 decode_stage（ENABLE_M 为 0 和 1）、execute_stage、memory_stage、writeback_stage、pipeline_control、forwarding_unit、hazard_detection、branch_flush 和 rv32i_regression，全部通过。RV32I 的 49 个程序仍为 277 次退休、573 拍，与接入前相同。

execute_stage 脚本首次运行因手写源列表缺少新译码器而展开失败，补入后通过，RTL 未改。

### 变异检查

在临时副本中注入 16 种改动，运行两个单元自检、译码自检和整核回归，检出 14 种：重复请求、忽略取消、EX/MEM 受阻时仍取走结果、提前释放 ID/EX、提前送出 EX、未选 MDU 结果、issued 不清零、乘除结果接反、运算分派错误、MDU 默认步数错误、整核步数错误、使用未前递的操作数、取指错误时仍置 mdu_en、ENABLE_M=0 时仍接受 M 编码。

未检出的两种不影响行为：

- 完成条件不再要求 issued。同时至多一笔在途，结果有效时 issued 必为 1。
- 断开 MDU 的 flush。请求已由 execution_control 屏蔽，且测试平台确认发出后不会再被取消，复位另有清除路径。保留该连接作为保护。

## 综合与 50 MHz 布线

从仓库根目录运行 `bash scripts/synthesis/pipeline5/run_rv32im_synth.sh`。运行目录 build/rv32im_synth/run.QNrTlmkm，退出码 0，Vivado 2024.1.1，xc7z020clg400-1，独立综合，端口延迟为 0。0 错误、0 严重警告，无锁存器和组合环路。

| 顶层（综合后） | LUT | FF | BRAM | DSP | 10 ns WNS |
|---|---:|---:|---:|---:|---:|
| pipeline_mdu | 428 | 177 | 0 | 4 | +3.056 ns |
| rv32im_pipeline_core | 1,951 | 1,181 | 0 | 4 | −4.603 ns |
| rv32im_pipeline_system | 1,959 | 1,184 | 9 | 4 | −4.087 ns |

与 03.13 的 RV32I 系统相比，增加 435 LUT、179 FF、4 DSP。BRAM 由 8.5 变为 9，两次使用的程序镜像不同。

同一系统网表以 20 ns 约束布局布线：

| 检查 | 结果 |
|---|---|
| 建立 | 通过，WNS +1.399 ns，TNS 0。最差路径 17.904 ns，17 级逻辑，由 MEM/WB 到取指 PC 存储的写使能 |
| 保持，寄存器之间 | 通过，最差 +0.114 ns |
| 保持，含端口 | 9 个违例，最差 −1.081 ns，从 rst_n 输入端口出发 |
| 资源 | 1,873 LUT、1,184 FF、9 BRAM、4 DSP |

最差路径仍是 03.13 的前递、分支到取指重定向，不经过 MDU。建立余量比 RV32I 时的 +1.893 ns 少 0.494 ns。rst_n 的违例来自独立布线的零输入延迟，需在板级同步复位下复查。

## 局限

- 混合依赖与 riscv-tests 见 [03.17 记录](../rv32im_hazard_regression/verification.md)。随机混合程序见 [03.18 记录](../rv32im_random_regression/verification.md)。
- 布线为独立模式，未做板级实现、布线后仿真和板测。10 ns 仍不满足。
