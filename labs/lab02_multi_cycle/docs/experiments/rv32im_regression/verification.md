# RV32IM System — Step 12 功能验证

[运行入口](../../../../../scripts/regression/multi_cycle/run_rv32im_regression.sh) · [程序生成](../../../../../software/tests/multi_cycle/rv32im_cases.py) · [指令参考模型](../../../../../verification/cores/multi_cycle/reference/rv32im.py) · [逐条比较](../../../../../software/tests/multi_cycle/rv32im_regression.py) · [测试平台](../../../../../verification/cores/multi_cycle/tb/rv32im_regression_tb.sv) · [逐拍检查](../../../../../verification/cores/multi_cycle/assertions/rv32im_checks.svh)

## 验收结果

在 rv32im_multicycle_system 上开启 ENABLE_M，保持基准 MMIO 关闭。XSim 2024.1.1 与 Icarus Verilog 11.0 各通过下表全部程序。两次编译、展开、仿真、比较的入口退出码均为 0，未发现意外停机、超时、断言失败、缺失提交或差异。下表按同一批程序计一次，周期数仅用于检查提交延迟，排除启动复位、取消前缀、停机路径和停机观察拍。

| 程序来源 | 程序数 | 正常提交 | 正常路径拍数 |
|---|---:|---:|---:|
| 定向与故障 | 78 | 524 | 5,096 |
| riscv-tests 用户态子集 | 46 | 12,197 | 63,181 |
| 随机种子 0 至 99 | 100 | 114,783 | 843,280 |
| 合计 | 224 | 127,504 | 911,557 |

随机程序每个种子正常提交 1,130 至 1,169 条，全部以 EBREAK 结束。逐条轨迹、最终数据存储器、测试镜像、程序顺序、覆盖文件和比较日志在两种仿真器之间逐字节一致。初次核对时，监视器提前清除了加载标志，记录的地址为零。现由实际读掩码和存储事件选择地址，保留请求地址交叉检查。另外补入交替位运算，弥补首次覆盖报告中 0xaaaaaaaa 与 0x55555555 两个空项。两处均为验证端修改。

[比较日志](comparison.txt) · [每个程序的结果](results.tsv) · [功能覆盖与各助记符次数](bins.txt) · [状态转移计数](edges.txt)

实验目录为 build/legacy/multi_cycle/rv32im_regression/xsim/run.FbLtj5JC 与 build/legacy/multi_cycle/rv32im_regression/iverilog/run.7Sk1SyXj。上面四份归档逐字节复制自 XSim 目录中的 comparison.log、results.tsv、bins.txt 和 edges.txt。外部源码树 HEAD 为 87d3bcf7ad7992cf0ba24633bef81f2f5b3de3e2。

## 如何复现

从多周期架构目录运行。使用 Python 3.10.12、GNU RISC-V Binutils 2.39 和 Bash。默认工具前缀为 riscv64-unknown-elf-，可通过 RISCV_PREFIX 覆盖。定向和随机只需要 as、ld、objcopy，外部用例另需同前缀的 gcc 预处理器和本地 Git 源码树。生成器从同目录复用 Step 08 的定向程序和指令列表。默认命令执行 78 个定向程序及 100 个随机程序。

~~~bash
set -e
bash scripts/regression/multi_cycle/run_rv32im_regression.sh xsim
bash scripts/regression/multi_cycle/run_rv32im_regression.sh iverilog
~~~

复现上表时，将 RISCV_TESTS 指向已有的 riscv-tests 根目录。两种仿真器使用同一份源码。每个启动命令打印独立输出目录。把两个输出目录分别赋给 XS 和 IV，可以直接比较。

~~~bash
set -e
for sim in xsim iverilog; do
    bash scripts/regression/multi_cycle/run_rv32im_regression.sh "$sim" --first 0 --seeds 100 --suite "$RISCV_TESTS"
done
cmp "$XS/images.txt" "$IV/images.txt"
cmp "$XS/trace.txt" "$IV/trace.txt"
cmp "$XS/edges.txt" "$IV/edges.txt"
~~~

单个种子可用以下命令复现。定向组会一并运行，覆盖门槛仍生效。已在 Icarus 单独复跑种子 37，结果与完整回归的 1,148 次提交一致。每次运行创建 build/rv32im_regression/仿真器/run.*/，包含 cases.json、程序汇编、ELF、分离的 IMEM/DMEM HEX、仿真日志、trace.txt、results.tsv、bins.txt、edges.txt 和 comparison.log。程序编号为 cases.json 的零起始下标。若 Python 发现逐条差异，first_mismatch.txt 给出程序名或种子、PC、操作、提交号、首个错误字段与期望及实际事件。仿真断言直接写入对应仿真日志并中止。

~~~bash
bash scripts/regression/multi_cycle/run_rv32im_regression.sh iverilog --first 37 --seeds 1
~~~

## 独立参考与随机约束

- GNU 工具链按 RV32IM/ILP32 生成镜像，禁用压缩编码和链接松弛。Python 从 32 位机器字提取字段和立即数，执行自身的指令语义。模型从 PC=0、x0=0、其余寄存器未定义开始，分别装入 IMEM 和 DMEM。首个非法取指、访存、解码或调试停机生成停止事件。
- 随机程序用固定种子初始化 x1 至 x31 和数据窗口。x31 保留为 DMEM 基址，x30 供 AUIPC/JALR 使用。每个程序选择 1,000 组操作，访存宽度决定合法对齐，控制流模板只向前跳转。链接后检查 IMEM 与 DMEM 各不超过 32 KiB。定向循环、调用、返回及依赖链另测，两个校验程序独立核对 1 至 10 的和及 1 至 5 的平方和，均为 55。
- Python 使用任意精度整型求乘积。对有符号除法先用绝对值做整数除法，再修正商符号，用被除数减去商与除数的积求余。单独处理除零和有符号溢出。每条指令按 32 位截断。
- 上升沿非阻塞更新前采样。比较连续序号、PC、机器字、实际下一 PC、有效写使能、目的寄存器与数据、访存字节地址、读写掩码和使能字节、每条拍数。非提交的故障单列拍数、序号、原因、PC、指令、地址和指令有效位。核对事件总长度及所有 8192 个 DMEM 字的最终值，包括非法存储可能别名的区域。测试中另在内存副本上逐一翻转提交行的 13 个字段，比较器逐项拒绝。原始运行轨迹未改动。

## 逐拍检查与覆盖边界

监视器检查提交序号、写回与 x0、PC 和状态更新、IR/ALUOut/MDUResult 保持与写使能、MDU 互锁与最多 34 个 WAIT 沿、访存时机与数据稳定性、READ_FIRST 和停用保持。按有效条件检查控制、地址、结果和使能字节的未知值。复位和故障期禁止副作用，停机后连续观察四拍。独立前缀在 MEM_WR 写入沿前、MDU_WAIT 普通除法中途各复位一次，重启后观察 42 拍，检查 x3、存储器哨兵、忙与完成信号及无迟到写回。

| 预定义功能分组 | 命中 | 说明 |
|---|---:|---|
| 正常提交指令 | 46/46 | 38 种 RV32I，8 种 RV32M，FENCE 核对 3 拍及无写入 |
| 条件分支 | 12/12 | 六个条件分别取和不取 |
| 停止原因 | 9/9 | 非法编码、取指访问或错位、加载与存储的越界或错位、ECALL 和 EBREAK |
| 寄存器及依赖 | 37/37 | 32 种 rd 及源相同、读写重叠、相邻依赖和回绕 |
| ALU 边界 | 16/16 | 0、1、−1、两端、两种交替位和三个寄存器移位的 0、31、32 |
| 立即数 | 10/10 | I/S/B/U/J 编码两端，包含错误目标的边界尝试 |
| 跳转目标 | 6/6 | 前后向、清最低位、JALR 同寄存器、丢弃链接、未取错位目标 |
| 访存 | 22/22 | 各加载存储类型和合法通道、首尾字节，按小端解释 |
| M 边界 | 26/26 | 全一高字、混合符号、四组符号组合、除零、溢出、末轮及相邻乘除 |

覆盖项由执行到的真实机器字、输入值和结果形成，只有比对通过才接受。全部 184 个预定义功能项命中。另记录 20 个逻辑状态和 35 条整核正常可达转移。edges.txt 三列依次为源状态编号、目的状态编号、次数。矩阵排除复位跳转、非法内部状态注入和单发射整核无法产生的 START 遇忙自环。该自环由 control_unit 自检单独激励。错位复位向量取指由 Step 08 的 RESET_PC=2 实例单独检查。状态与功能矩阵属于定向验收范围，未统计源代码行或翻转覆盖率。

## 外部程序的兼容范围

使用本地 riscv-tests 的 isa/rv32ui 和 isa/rv32um 汇编体、标量测试宏及[本地环境头](../../../../../software/tests/multi_cycle/rv32im_env/riscv_test.h)。正文从 0 链接，数据从 0x10000 链接。保留原程序中的测试与比较，使用 EBREAK 表示通过、ECALL 表示失败，逐次核对提交并要求最终走通过路径。38 个 rv32ui 和全部 8 个 rv32um 程序通过。未引入特权启动、CSR、主机通信或外部仿真器。

| 排除项 | 原因 |
|---|---|
| rv32ui/fence_i | 程序自修改并执行 FENCE.I，当前指令 ROM 与数据 RAM 独立，FENCE.I 非法 |
| rv32ui/ma_data | 要求非对齐访存正常完成，本核按本地执行环境产生对齐故障 |
| 其他测试族与特权环境 | 当前范围为 RV32IM 整数用户程序，不含 CSR、中断、虚拟内存或其他扩展 |

本次结果适用于上述兼容子集。未执行完整官方架构认证。

## 配套回归

两种仿真器分别运行以下命令。control_unit 覆盖 START 忙时保持，默认 Core 检查所有八种 M 编码拒绝，存储器自检检查禁用保持与写时读旧值。乘法和除法单元每个操作码各 1,024 组固定种子随机数及 100 组定向数。RV32I 定向回归继续通过 49 个程序和 277 次提交。

~~~bash
set -e
for sim in xsim iverilog; do
    for unit in control_unit rv32im_multicycle_core multicycle_decoder synchronous_instruction_memory \
        synchronous_data_memory multicycle_mdu multiplier_dsp divider_iterative rv32im_integration; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
    bash scripts/regression/multi_cycle/run_rv32i_regression.sh "$sim"
done
~~~

本步只增加验证工具与记录。Step 11 的 10 ns System 建立违例仍待布局布线后复核。
