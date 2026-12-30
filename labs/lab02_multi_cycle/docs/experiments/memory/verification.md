# Step 04 — 同步 IMEM 与 DMEM

[取指时序与测试](../synchronous_instruction_memory/verification.md) · [数据端口与掩码测试](../synchronous_data_memory/verification.md) · [地址契约](../../specifications/rv32im_multicycle_core.md)

## 复现命令

在仓库根目录执行。Vivado 2024.1 安装目录下的 bin 需在 PATH 中。每次执行均创建独立构建目录。

~~~bash
set -e
for sim in iverilog xsim; do
    for unit in synchronous_instruction_memory synchronous_data_memory control_pkg multicycle_decoder multicycle_lsu; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
done
bash scripts/synthesis/multi_cycle/run_memory_synth.sh
~~~

## RTL 自检

Icarus Verilog 11.0 和 XSim 2024.1.1 各通过 IMEM 10 拍和 DMEM 64 拍自检，每拍并行验证 AW=13 和 AW=2。各自通过控制包、135172 个双配置译码向量与 898 项 LSU 回归。十次运行返回码均为 0，编译、展开与仿真日志没有错误或警告。控制包回归现使用真实译码器和两块真实存储器。

[脚本](../../../../../scripts/simulation/multi_cycle/run_unit_tb.sh) 将 [边界镜像](../../../../../verification/cores/multi_cycle/data/memory_edges.hex) 和 [小容量镜像](../../../../../verification/cores/multi_cycle/data/memory_small.hex) 放入独立运行目录。RTL 日志位于 build/模块名/{iverilog,xsim}/run.*/。检查首尾合法本地字索引、使能保持、上升沿前后读数及接收者采样值。完整字节地址在截断前的检查和取指/数据故障由后续 Core 与 System 负责。

## Vivado 2024.1.1 独立综合与网表

目标 xc7z020clg400-1。分别以两块存储器作顶层，保留默认 AW=13。IMEM 用脚本生成的满容量 8192 字伪随机镜像避免空 ROM 被优化。DMEM 使用空 INIT_FILE，先由网表测试完成全地址写入。两块均生成检查点和功能网表，脚本返回 0。[综合 Tcl](../../../../../scripts/synthesis/multi_cycle/synth_memories.tcl) · [运行入口](../../../../../scripts/synthesis/multi_cycle/run_memory_synth.sh)

| 顶层 | RAMB36E1 | Slice LUT | FF | DSP | WNS (ns) | WHS (ns) |
|---|---:|---:|---:|---:|---:|---:|
| synchronous_instruction_memory | 8 | 0 | 0 | 0 | 5.565 | -0.444 |
| synchronous_data_memory | 8 | 0 | 0 | 0 | 5.565 | -0.489 |

每块占 8/140 个 Block RAM Tile，两个独立结果相加为 16/140。检查所有 BRAM 的 DOA_REG、DOB_REG 均为 0。DMEM 活动端口 A 使用 READ_FIRST。IMEM 为只读端口，原语的写模式不参与取指。

**时序限制**：综合后对 clk 设置 10 ns，输入与输出延迟均假定为 0 ns。两份报告的建立裕量为正，保持检查均有违例，最差路径从输入端口到 BRAM。Timing 38-242 提示独立综合缺少 HD.CLK_SRC，无法估计实际时钟延迟和偏斜。此处的估计不能用于判定整核运行频率。后续在真实上下游寄存器和生成时钟下检查布线后 setup、hold 及脉宽。本次没有布局布线或上板。

**综合警告**：Synth 8-7080 表示未满足并行综合条件。Synth 8-6841 指出 AW=13 超过原生多字节写映射的 12 位阈值，Vivado 将 32 位数据按宽度拆为多个单写使能 BRAM。这个选择保留了外部四通道接口。

**综合网表功能检查**：[memory_netlist_tb](../../../../../verification/cores/multi_cycle/tb/memory_netlist_tb.sv) 通过 XSim 和 UNISIM 原语模型仿真。独立重建确定性镜像，检查每个 ROM 字，向相同索引的 RAM 写入其反码，逆序回读全部 8192 个字，再逐一切换 16 种写掩码并检查旧字、合并后新字、禁用保持与禁止写入。检查在上升沿后 1 ns 采样，采用功能网表，无 SDF 延迟标注。

本次成功运行位于 build/legacy/multi_cycle/memory/synth/run.Wkr3R9Xy/，包含 vivado.log、两个顶层的 *_utilization.rpt、*_timing.rpt、*_primitive.rpt、*.dcp、*_funcsim.v，以及 rom.log、ram.log、tb.log、xelab.log 和 xsim.log。构建产物由 Git 忽略。

首次运行的额外路径报告使用了 Vivado 不支持的 all_inputs 选项，已改为对非时钟输入和全部输出设置延迟并输出 timing_summary。首次网表仿真因临时 imem.mem 在仿真阶段已不存在而失败。测试平台改为独立生成相同参考序列，完整脚本在新目录通过。所有字和写掩码比较仍然启用。
