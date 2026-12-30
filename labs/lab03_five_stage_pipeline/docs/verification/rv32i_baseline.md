# Lab 02 → Lab 03 RV32I 退休比较协议

从仓库根目录运行 `bash scripts/regression/multi_cycle/run_rv32i_regression.sh iverilog`。本轮输出目录为 build/legacy/multi_cycle/rv32i_regression/iverilog/run.0fAoQnQH。compile.log、simulation.log、comparison.log、images.txt、trace.txt 和各用例镜像在该目录。使用 [原程序生成器](../../../../software/tests/multi_cycle/rv32i_regression.py) 的 programs() 顺序作为 case ID。每行一条指令，.option norvc，riscv64-unknown-elf-as -march=rv32i -mabi=ilp32，riscv64-unknown-elf-objcopy -O binary -j .text，按小端字转换。复用这些镜像时保持 RESET_PC=0、两块 32 KiB 存储器和 DMEM_BASE=0x10000，并沿用 [测试平台](../../../../verification/cores/multi_cycle/tb/rv32i_regression_tb.sv) 的内存初始化。

## 实测基线

49 例，277 次正常退休，38 种助记符，12 种分支结果。监视器逐拍断言 dmem_en 与非零 wstrb 构成的真实写事件和退休 store 一致，检查地址、数据和掩码。trace.txt 的 22 次写对应 6 次字节、4 次半字、12 次字写。现有日志通过断言关联实际写沿与退休记录，未单独导出总线文件。

| ID | 程序 | 正常退休 | 写事件 | 至末次退休周期 |
|---|---|---:|---:|---:|
| 0 | alu | 124 | 0 | 618 |
| 1 | beq | 4 | 0 | 20 |
| 2 | bne | 4 | 0 | 20 |
| 3 | blt | 4 | 0 | 20 |
| 4 | bge | 4 | 0 | 20 |
| 5 | bltu | 4 | 0 | 20 |
| 6 | bgeu | 4 | 0 | 20 |
| 7 | call | 13 | 0 | 65 |
| 8 | untaken | 1 | 0 | 5 |
| 9 | lanes | 28 | 9 | 174 |
| 10 | checksum | 54 | 11 | 290 |
| 11 | offsets | 5 | 1 | 25 |
| 12 | positive_offset | 4 | 1 | 20 |
| 13 | lw_1_1 | 2 | 0 | 10 |
| 14 | lw_1_-4 | 2 | 0 | 10 |
| 15 | lw_2_0 | 2 | 0 | 10 |
| 16 | lw_0_0 | 2 | 0 | 10 |
| 17 | lw_0_-1 | 2 | 0 | 10 |
| 18 | sw_1_1 | 2 | 0 | 10 |
| 19 | sw_1_-4 | 2 | 0 | 10 |
| 20 | sw_2_0 | 2 | 0 | 10 |
| 21 | sw_0_0 | 2 | 0 | 10 |
| 22 | sw_0_-1 | 2 | 0 | 10 |
| 23 | target_0 | 0 | 0 | 0 |
| 24 | target_1 | 0 | 0 | 0 |
| 25 | target_2 | 0 | 0 | 0 |
| 26 | target_3 | 1 | 0 | 5 |
| 27 | target_4 | 1 | 0 | 5 |
| 28 | target_5 | 1 | 0 | 5 |
| 29 | target_6 | 0 | 0 | 0 |
| 30 | target_7 | 1 | 0 | 5 |
| 31 | target_8 | 0 | 0 | 0 |
| 32 | illegal_ffffffff | 0 | 0 | 0 |
| 33 | illegal_0000100f | 0 | 0 | 0 |
| 34 | illegal_00001067 | 0 | 0 | 0 |
| 35 | illegal_02001013 | 0 | 0 | 0 |
| 36 | illegal_40007033 | 0 | 0 | 0 |
| 37 | illegal_00002063 | 0 | 0 | 0 |
| 38 | illegal_00003003 | 0 | 0 | 0 |
| 39 | illegal_00003023 | 0 | 0 | 0 |
| 40 | illegal_30001073 | 0 | 0 | 0 |
| 41 | illegal_02000033 | 0 | 0 | 0 |
| 42 | illegal_02001033 | 0 | 0 | 0 |
| 43 | illegal_02002033 | 0 | 0 | 0 |
| 44 | illegal_02003033 | 0 | 0 | 0 |
| 45 | illegal_02004033 | 0 | 0 | 0 |
| 46 | illegal_02005033 | 0 | 0 | 0 |
| 47 | illegal_02006033 | 0 | 0 | 0 |
| 48 | illegal_02007033 | 0 | 0 | 0 |

## 03.13 的比较规则

1. 全部 49 个程序可作为架构行为输入。illegal_0200… 系列需关闭 M，target_* 需相同的取指范围与对齐规则。每例复位后从 order 0 开始，按原 trace.txt 的 case、delta_cycles、order、pc、instr、next_pc、rd_we、rd、rd_data、mem_addr、rmask、wstrb、rdata、wdata 读取。case 与周期为十进制，其余数值为十六进制。
2. 仅正常退休推进模型。严格比较 order、pc、instr、next_pc、rd_we，写入时比较非零 rd 与数据。逐条核对掩码，访存时比较有效字节地址，读写数据按掩码选通字节比较。无效字段可忽略，有效字段出现 X/Z 即失败。停止事件单独比较原因、PC、指令有效位及有效指令、错误地址和两端内存抽样，检查无多余退休或写入。
3. Lab 03 适配器逐沿保存真实 RAM 写使能、字索引、字节掩码和写数据。按程序顺序与预期 store 及退休 store 三方匹配，用基址加字索引乘四核对对齐地址。允许 MEM 先写、WB 后退休，重复、缺失、错误路径写或停机时未配对均失败。
4. Lab 02 的 events() 和 check() 包含各指令固定延迟，TB 还检查 S_MEM_WR、内部控制和复位状态。保留原检查。Lab 03 接入时独立采样退休事件，跳过跨核周期相等约束，保留超时和前进性检查。03.13 双核跑通再抽取共用代码。

## 性能记录

本轮 1,437 周期为各用例从释放复位到最后一次正常退休的间隔之和，排除 halt 延迟和停止保持。无退休用例贡献零。跨核使用相同区间，CPI = 总周期 / 总退休数，IPC 取倒数。停顿事件允许重叠，周期归因另设互斥优先级。此回归含大量故障短程序，正式性能比较另用统一微基准与 CoreMark。

## 03.13 执行结果

[流水线对比脚本](../../../../software/tests/pipeline5/rv32i_pipeline_regression.py) 直接导入 Lab 02 的程序与参考模型，按上述规则比较。每次运行重新生成 Lab 02 日志。[结果](../experiments/rv32im_pipeline_core/verification.md)
