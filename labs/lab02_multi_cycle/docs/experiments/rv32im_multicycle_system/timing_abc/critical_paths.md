# rv32im_multicycle_system / rv32im_multicycle_core — 建立路径排名

本页逐条记录四份实际 Routed DCP 上的前 10 条全局建立路径和前 10 条内部建立路径。各行的“始端”保留 Vivado 的发起引脚。FDRE 的 /C 是时钟起点，/R 是同步复位控制引脚。OOC 数据输出是端口。逻辑和布线的数值均为数据路径分量，检查还计入时钟偏差、时钟不确定性及单元建立要求。均为 cpu_clk 上升沿到下一上升沿，慢角，单位 ns。完整前 20 条含原语列表和布线位置，文末附带各顶层与目标频率的原始路径报告。

## 如何读每条记录

- **C** 从 Core 的 dp/instr_reg 或其复制寄存器发起。[datapath.sv](../../../../../../rtl/cores/rv32/multi_cycle/core/datapath.sv) 的 IR → [multicycle_decoder.sv](../../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_decoder.sv) → [control_unit.sv](../../../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) 的操作数及运算选择 → [共享 ALU](../../../../../../rtl/common/alu/alu.sv) → 地址、范围、对齐、故障及访问控制。输出到不同数据位时，末级放置和布线不同。
- **S** 从 System 的 IMEM 同步读出及指令相关复制单元发起。[synchronous_instruction_memory.sv](../../../../../../rtl/common/memory/synchronous_instruction_memory.sv) → [System](../../../../../../rtl/cores/rv32/multi_cycle/top/rv32im_multicycle_system.sv) → IR 相关控制与同一条 ALU/访存检查链。100 MHz 的发起点是 IMEM 层级内的 FDRE 副本，50 MHz 起点是 RAMB36E1 的时钟引脚。不能只凭综合网名将源认定为独立的 ALU 寄存器。
- **W** 到 Core 数据写端口。**T** 到提交接口的写数据位。[Core](../../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 选择实时结果或保存地址，计算访问上界；控制器生成访存授权，[datapath](../../../../../../rtl/cores/rv32/multi_cycle/core/datapath.sv) 依据授权选择访存阶段，[LSU](../../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_lsu.sv) 用最终字节选通屏蔽写数据，数据通路将其送往提交输出。每条路径均为控制条件影响数据位，组合层级与分散布线叠加，输出口还受零延迟 OOC 假设影响。
- **F** 到故障指令寄存器的同步控制端。共享 ALU 的结果影响访存判定，[控制器](../../../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) 给出故障事件，[首次故障锁存](../../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 依据故障及 IF 状态选择 IR 或零。违例位于控制锥，不是指令各位直接复制的开销。这里是内部真实检查，不能靠去掉外部延迟约束使其通过。
- 上述是到达对应节点的 RTL 结构归属。Vivado 跨层级折叠和复制逻辑，具体布线穿过哪些门需按每行原始报告核对。各条路径均按普通单拍约束计时。没有将逻辑相关性当作时序例外。


## System 100 MHz

### 全局建立

[建立 20 条](system_100/setup20.rpt) · [参数表](system_100/setup.tsv) · [保持 20 条](system_100/hold20.rpt) · [保持参数表](system_100/hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][26]` | cpu_clk | 10.000 | -9.119 | 17.417 | 4.799 | 12.618 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 2 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][0]` | cpu_clk | 10.000 | -9.077 | 17.375 | 4.799 | 12.576 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 3 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][12]` | cpu_clk | 10.000 | -9.032 | 17.330 | 4.799 | 12.531 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 4 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][21]` | cpu_clk | 10.000 | -8.968 | 17.266 | 4.675 | 12.591 | 26 | CARRY4=11 LUT3=1 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 5 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][2]` | cpu_clk | 10.000 | -8.933 | 17.232 | 4.799 | 12.433 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 6 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][24]` | cpu_clk | 10.000 | -8.916 | 17.215 | 4.799 | 12.416 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 7 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][4]` | cpu_clk | 10.000 | -8.881 | 17.179 | 4.799 | 12.380 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 8 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][7]` | cpu_clk | 10.000 | -8.850 | 17.148 | 4.799 | 12.349 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 9 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][11]` | cpu_clk | 10.000 | -8.819 | 17.118 | 4.675 | 12.443 | 26 | CARRY4=11 LUT3=1 LUT4=1 LUT5=1 LUT6=12 | S-T |
| 10 | `imem/alu_result0_i_12_psbram_2_replica/C` | `retire[retire_mem_wdata][8]` | cpu_clk | 10.000 | -8.818 | 17.117 | 4.799 | 12.318 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=1 LUT6=12 | S-T |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`retire` 有 20 条。最大与最小逻辑级数分别为 27 和 26。

### 仅内部建立

[建立 20 条](system_100/internal_setup20.rpt) · [参数表](system_100/internal_setup.tsv) · [保持 20 条](system_100/internal_hold20.rpt) · [保持参数表](system_100/internal_hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][31]/R` | cpu_clk | 10.000 | -8.327 | 17.667 | 4.799 | 12.868 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 2 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][4]/R` | cpu_clk | 10.000 | -8.327 | 17.667 | 4.799 | 12.868 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 3 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][5]/R` | cpu_clk | 10.000 | -8.327 | 17.667 | 4.799 | 12.868 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 4 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][25]/R` | cpu_clk | 10.000 | -8.232 | 17.667 | 4.799 | 12.868 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 5 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][12]/R` | cpu_clk | 10.000 | -8.120 | 17.558 | 4.799 | 12.759 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 6 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][13]/R` | cpu_clk | 10.000 | -8.120 | 17.558 | 4.799 | 12.759 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 7 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][23]/R` | cpu_clk | 10.000 | -8.120 | 17.558 | 4.799 | 12.759 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 8 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][30]/R` | cpu_clk | 10.000 | -8.120 | 17.558 | 4.799 | 12.759 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 9 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][6]/R` | cpu_clk | 10.000 | -8.120 | 17.558 | 4.799 | 12.759 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |
| 10 | `imem/alu_result0_i_12_psbram_2_replica/C` | `core/fault_info_reg[fault_instr][10]/R` | cpu_clk | 10.000 | -8.116 | 17.554 | 4.799 | 12.755 | 27 | CARRY4=11 LUT3=2 LUT4=1 LUT5=2 LUT6=11 | S-F |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`core/fault_info_reg` 有 20 条。最大与最小逻辑级数分别为 27 和 27。

## System 50 MHz

### 全局建立

[建立 20 条](system_50/setup20.rpt) · [参数表](system_50/setup.tsv) · [保持 20 条](system_50/hold20.rpt) · [保持参数表](system_50/hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][8]` | cpu_clk | 20.000 | -0.998 | 19.172 | 5.486 | 13.686 | 28 | CARRY4=9 LUT2=1 LUT3=3 LUT4=2 LUT5=5 LUT6=8 | S-T |
| 2 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][3]` | cpu_clk | 20.000 | -0.957 | 19.131 | 5.486 | 13.645 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=3 LUT5=5 LUT6=8 | S-T |
| 3 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][17]` | cpu_clk | 20.000 | -0.931 | 19.105 | 5.486 | 13.619 | 28 | CARRY4=9 LUT2=1 LUT3=3 LUT4=2 LUT5=5 LUT6=8 | S-T |
| 4 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][21]` | cpu_clk | 20.000 | -0.860 | 19.034 | 5.486 | 13.548 | 28 | CARRY4=9 LUT2=1 LUT3=3 LUT4=2 LUT5=5 LUT6=8 | S-T |
| 5 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][25]` | cpu_clk | 20.000 | -0.851 | 19.025 | 5.486 | 13.539 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=3 LUT5=5 LUT6=8 | S-T |
| 6 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][16]` | cpu_clk | 20.000 | -0.851 | 19.025 | 5.486 | 13.539 | 28 | CARRY4=9 LUT2=1 LUT3=3 LUT4=2 LUT5=5 LUT6=8 | S-T |
| 7 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][6]` | cpu_clk | 20.000 | -0.839 | 19.013 | 5.486 | 13.527 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=3 LUT5=5 LUT6=8 | S-T |
| 8 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][12]` | cpu_clk | 20.000 | -0.820 | 18.994 | 5.486 | 13.508 | 28 | CARRY4=9 LUT2=1 LUT3=3 LUT4=3 LUT5=5 LUT6=7 | S-T |
| 9 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][9]` | cpu_clk | 20.000 | -0.820 | 18.994 | 5.486 | 13.508 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=3 LUT5=5 LUT6=8 | S-T |
| 10 | `imem/rdata_reg_2/CLKARDCLK` | `retire[retire_mem_wdata][30]` | cpu_clk | 20.000 | -0.808 | 18.983 | 5.486 | 13.497 | 28 | CARRY4=9 LUT2=1 LUT3=3 LUT4=3 LUT5=5 LUT6=7 | S-T |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`retire` 有 20 条。最大与最小逻辑级数分别为 28 和 28。

### 仅内部建立

[建立 20 条](system_50/internal_setup20.rpt) · [参数表](system_50/internal_setup.tsv) · [保持 20 条](system_50/internal_hold20.rpt) · [保持参数表](system_50/internal_hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][2]/R` | cpu_clk | 20.000 | -0.351 | 19.597 | 5.486 | 14.111 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 2 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][31]/R` | cpu_clk | 20.000 | -0.351 | 19.597 | 5.486 | 14.111 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 3 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][10]/R` | cpu_clk | 20.000 | -0.207 | 19.451 | 5.486 | 13.965 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 4 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][19]/R` | cpu_clk | 20.000 | -0.207 | 19.451 | 5.486 | 13.965 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 5 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][21]/R` | cpu_clk | 20.000 | -0.207 | 19.451 | 5.486 | 13.965 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 6 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][22]/R` | cpu_clk | 20.000 | -0.207 | 19.451 | 5.486 | 13.965 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 7 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][23]/R` | cpu_clk | 20.000 | -0.207 | 19.451 | 5.486 | 13.965 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 8 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][25]/R` | cpu_clk | 20.000 | -0.144 | 19.487 | 5.486 | 14.001 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 9 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][4]/R` | cpu_clk | 20.000 | -0.144 | 19.487 | 5.486 | 14.001 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |
| 10 | `imem/rdata_reg_2/CLKARDCLK` | `core/fault_info_reg[fault_instr][5]/R` | cpu_clk | 20.000 | -0.144 | 19.487 | 5.486 | 14.001 | 28 | CARRY4=9 LUT2=1 LUT3=2 LUT4=2 LUT5=4 LUT6=10 | S-F |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`core/fault_info_reg` 有 20 条。最大与最小逻辑级数分别为 28 和 28。

## Core 100 MHz

### 全局建立

[建立 20 条](core_100/setup20.rpt) · [参数表](core_100/setup.tsv) · [保持 20 条](core_100/hold20.rpt) · [保持参数表](core_100/hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `dp/instr_reg[1]_replica/C` | `dmem_wdata[0]` | cpu_clk | 10.000 | -10.369 | 18.682 | 4.068 | 14.614 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-W |
| 2 | `dp/instr_reg[1]_replica/C` | `retire[retire_mem_wdata][0]` | cpu_clk | 10.000 | -10.369 | 18.682 | 4.068 | 14.614 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-T |
| 3 | `dp/instr_reg[1]_replica/C` | `dmem_wdata[21]` | cpu_clk | 10.000 | -10.349 | 18.662 | 4.068 | 14.594 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-W |
| 4 | `dp/instr_reg[1]_replica/C` | `retire[retire_mem_wdata][21]` | cpu_clk | 10.000 | -10.349 | 18.662 | 4.068 | 14.594 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-T |
| 5 | `dp/instr_reg[1]_replica/C` | `dmem_wdata[28]` | cpu_clk | 10.000 | -10.343 | 18.656 | 4.068 | 14.588 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-W |
| 6 | `dp/instr_reg[1]_replica/C` | `retire[retire_mem_wdata][28]` | cpu_clk | 10.000 | -10.343 | 18.656 | 4.068 | 14.588 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-T |
| 7 | `dp/instr_reg[1]_replica/C` | `dmem_wdata[27]` | cpu_clk | 10.000 | -10.337 | 18.651 | 4.068 | 14.583 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-W |
| 8 | `dp/instr_reg[1]_replica/C` | `retire[retire_mem_wdata][27]` | cpu_clk | 10.000 | -10.337 | 18.651 | 4.068 | 14.583 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-T |
| 9 | `dp/instr_reg[1]_replica/C` | `dmem_wdata[1]` | cpu_clk | 10.000 | -10.312 | 18.625 | 4.068 | 14.557 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-W |
| 10 | `dp/instr_reg[1]_replica/C` | `retire[retire_mem_wdata][1]` | cpu_clk | 10.000 | -10.312 | 18.625 | 4.068 | 14.557 | 24 | CARRY4=5 LUT3=2 LUT4=1 LUT5=1 LUT6=15 | C-T |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`dmem_wdata` 有 10 条、`retire` 有 10 条。最大与最小逻辑级数分别为 24 和 24。

### 仅内部建立

[建立 20 条](core_100/internal_setup20.rpt) · [参数表](core_100/internal_setup.tsv) · [保持 20 条](core_100/internal_hold20.rpt) · [保持参数表](core_100/internal_hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][15]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 2 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][17]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 3 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][20]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 4 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][22]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 5 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][23]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 6 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][24]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 7 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][30]/R` | cpu_clk | 10.000 | -9.708 | 18.970 | 3.726 | 15.244 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 8 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][16]/R` | cpu_clk | 10.000 | -9.629 | 18.986 | 3.726 | 15.260 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 9 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][19]/R` | cpu_clk | 10.000 | -9.629 | 18.986 | 3.726 | 15.260 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |
| 10 | `dp/instr_reg[1]_replica/C` | `fault_info_reg[fault_instr][21]/R` | cpu_clk | 10.000 | -9.629 | 18.986 | 3.726 | 15.260 | 21 | CARRY4=2 LUT2=1 LUT3=1 LUT4=2 LUT5=3 LUT6=12 | C-F |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`fault_info_reg` 有 20 条。最大与最小逻辑级数分别为 21 和 21。

## Core 50 MHz

### 全局建立

[建立 20 条](core_50/setup20.rpt) · [参数表](core_50/setup.tsv) · [保持 20 条](core_50/hold20.rpt) · [保持参数表](core_50/hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `dp/instr_reg[0]/C` | `dmem_wdata[9]` | cpu_clk | 20.000 | -0.301 | 18.531 | 3.741 | 14.790 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=6 LUT6=10 | C-W |
| 2 | `dp/instr_reg[0]/C` | `retire[retire_mem_wdata][9]` | cpu_clk | 20.000 | -0.301 | 18.531 | 3.741 | 14.790 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=6 LUT6=10 | C-T |
| 3 | `dp/instr_reg[0]/C` | `dmem_wdata[5]` | cpu_clk | 20.000 | -0.289 | 18.519 | 3.741 | 14.778 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=6 LUT6=10 | C-W |
| 4 | `dp/instr_reg[0]/C` | `retire[retire_mem_wdata][5]` | cpu_clk | 20.000 | -0.289 | 18.519 | 3.741 | 14.778 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=6 LUT6=10 | C-T |
| 5 | `dp/instr_reg[0]/C` | `dmem_wdata[30]` | cpu_clk | 20.000 | -0.286 | 18.516 | 3.741 | 14.775 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=7 LUT6=9 | C-W |
| 6 | `dp/instr_reg[0]/C` | `retire[retire_mem_wdata][30]` | cpu_clk | 20.000 | -0.286 | 18.516 | 3.741 | 14.775 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=7 LUT6=9 | C-T |
| 7 | `dp/instr_reg[0]/C` | `dmem_wdata[26]` | cpu_clk | 20.000 | -0.286 | 18.515 | 3.741 | 14.774 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=7 LUT6=9 | C-W |
| 8 | `dp/instr_reg[0]/C` | `retire[retire_mem_wdata][26]` | cpu_clk | 20.000 | -0.286 | 18.515 | 3.741 | 14.774 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=7 LUT6=9 | C-T |
| 9 | `dp/instr_reg[0]/C` | `dmem_wdata[3]` | cpu_clk | 20.000 | -0.281 | 18.511 | 3.741 | 14.770 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=6 LUT6=10 | C-W |
| 10 | `dp/instr_reg[0]/C` | `retire[retire_mem_wdata][3]` | cpu_clk | 20.000 | -0.281 | 18.511 | 3.741 | 14.770 | 22 | CARRY4=3 LUT2=1 LUT4=2 LUT5=6 LUT6=10 | C-T |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`dmem_wdata` 有 10 条、`retire` 有 10 条。最大与最小逻辑级数分别为 22 和 22。

### 仅内部建立

[建立 20 条](core_50/internal_setup20.rpt) · [参数表](core_50/internal_setup.tsv) · [保持 20 条](core_50/internal_hold20.rpt) · [保持参数表](core_50/internal_hold.tsv)

|排名|始端|终点|时钟域|要求|余量|数据|逻辑|布线|级数|原语数量|RTL 路径类别|
|---:|---|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 1 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][20]/R` | cpu_clk | 20.000 | 0.033 | 19.345 | 3.741 | 15.604 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 2 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][21]/R` | cpu_clk | 20.000 | 0.033 | 19.345 | 3.741 | 15.604 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 3 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][23]/R` | cpu_clk | 20.000 | 0.033 | 19.345 | 3.741 | 15.604 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 4 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][7]/R` | cpu_clk | 20.000 | 0.033 | 19.345 | 3.741 | 15.604 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 5 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][14]/R` | cpu_clk | 20.000 | 0.035 | 19.340 | 3.741 | 15.599 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 6 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][26]/R` | cpu_clk | 20.000 | 0.035 | 19.340 | 3.741 | 15.599 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 7 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][11]/R` | cpu_clk | 20.000 | 0.047 | 19.426 | 3.741 | 15.685 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 8 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][24]/R` | cpu_clk | 20.000 | 0.047 | 19.426 | 3.741 | 15.685 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 9 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][8]/R` | cpu_clk | 20.000 | 0.047 | 19.426 | 3.741 | 15.685 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |
| 10 | `dp/instr_reg[0]/C` | `fault_info_reg[fault_instr][17]/R` | cpu_clk | 20.000 | 0.071 | 19.401 | 3.741 | 15.660 | 22 | CARRY4=3 LUT4=2 LUT5=5 LUT6=12 | C-F |

20 条中起点最多的是 20 条同源路径。按总线或寄存器名称归并终点后，`fault_info_reg` 有 20 条。最大与最小逻辑级数分别为 22 和 22。
