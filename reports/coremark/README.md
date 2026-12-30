# Task 03.22 · RV32IM CoreMark® RTL 仿真

2026-12-29。五种配置均通过两组 2K 参数的长仿真与 CRC 检查。这里的秒数来自 RTL 计时区间内的时钟沿数除以设定频率。频率沿用各核的板级自检配置。基准使用独立的仿真存储器和 MMIO，未上板、未做该配置的布局布线，未提交 EEMBC 认证。单周期扩大了存储器，流水线 1 步和 4 步也没有在这次测试中验证 50 MHz 收敛。

## 性能组

| 配置 | MHz | 迭代 | 周期 | 退休指令 | CPI | IPC | 目标秒数 | 迭代/秒 | 迭代/秒/MHz |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| single_cycle | 6.25 | 320 | 99,123,888 | 99,123,888 | 1.00000 | 1.00000 | 15.859822 | 20.176771 | 3.228283 |
| multi_cycle | 50 | 320 | 545,830,656 | 99,123,888 | 5.50655 | 0.18160 | 10.916613 | 29.313121 | 0.586262 |
| pipeline5，1 / 2 / 4 步各一次 | 50 | 880 | 524,633,014 | 272,588,042 | 1.92464 | 0.51958 | 10.492660 | 83.868149 | 1.677363 |

按每秒完成的迭代数，五级流水线是同频多周期的 **2.86 倍**，是 6.25 MHz 单周期的 **4.16 倍**。单周期的每 MHz 吞吐最高。不同核的迭代数按目标时长选择，直接对比总周期会混入工作量差异。流水线每次迭代约 596,174 拍，多周期约 1,705,721 拍。

[逐配置汇总](summary.tsv) · [原始日志和计数器](runs/) · [构建、运行和 CRC 检查输出](console.txt) · [工具版本](config.txt)

单线程、静态数据、32 KiB IMEM、32 KiB 数据地址窗口，代码和数据端口与 CPU 同频。单周期组合读，多周期和流水线同步读。全部被测 C 源文件使用 GCC 12.2.0 的同一组参数。

```text
-march=rv32im -mabi=ilp32 -O2 -ffreestanding -fno-builtin -fno-common -msmall-data-limit=0 -mstrict-align -nostdlib -static -Wl,--no-relax,--build-id=none
```

## 复现

从仓库根目录运行。需要 Bash、GNU Make、Git、Python 3.9+、GCC/G++、Perl、Verilator 5、可生成 RV32IM/ILP32 的 RISC-V GCC、Binutils 和相应软浮点 libgcc。默认交叉工具前缀为 riscv64-unknown-elf-，可设置 CROSS_COMPILE。此环境使用 Vitis GCC 12.2.0、G++ 11.4.0、PyPI verilator 5.38.0。该 wheel 的版本命令仅输出 UNKNOWN.REV，实际包版本见 config.txt。

```bash
# 仅缺少 Verilator 时，在 Linux x86-64 的本地构建目录安装
python3 -m pip install --only-binary=:all: --no-deps --target build/coremark/tools verilator==5.38.0

make coremark MODE=debug
make coremark
make coremark CORE=pipeline5 DIV_STEPS=2
make coremark CORE=multi_cycle COREMARK_DIR=/path/to/coremark
```

- 未指定 CORE 时运行全部五种配置。CORE=pipeline5 默认每拍 2 步，可选 1、2、4。ITERATIONS 可覆盖默认次数，若任一组不足 10 秒，正式运行返回非零。
- 首次运行从 [EEMBC 官方提交](https://github.com/eembc/coremark/tree/96a71e474305e2ba177bcc5427a46f5429582bc8) 导出所需源码、POSIX 参考移植及声明，缓存到 build/coremark/upstream。离线时用 COREMARK_DIR 指向这一版本的本地目录。构建前核对[源码 SHA-256](../../software/benchmarks/coremark/upstream.sha256)、上游 coremark.md5 和 [POSIX 参考文件](../../scripts/benchmarks/posix.sha256)。不修改基准算法或上游检查。
- 每次独立输出到 build/coremark 下。config.txt 记录版本，inputs.sha256 标识输入，artifacts.sha256 标识产物。可从各次输出目录执行 `sha256sum -c artifacts.sha256`。原始 ELF、反汇编、IMEM/DMEM 镜像、仿真器模型和编译日志保留在 build。
- MODE=debug 默认三次迭代，汇总明确标为 Debug Run，不报告成绩。短跑保留上游时长错误和 Errors detected，仅接受这一对预期提示。仍须通过两套 CRC、时钟计数、退出码和停机检查。

## 结果校验

[运行规则](https://github.com/eembc/coremark#run-rules)要求的两组输入均由 MMIO 运行时提供。2000 字节静态缓冲区分给三个算法，每个 666 字节。全部配置在每组都满足 10 秒门槛。校验组目标时长依次为 15.896079、10.945554、10.524346 秒。只用性能组计算吞吐。

| 种子 | seedcrc | list | matrix | state | final，320 次 | final，880 次 |
|---|---|---|---|---|---|---|
| 0, 0, 0x66 | e9f5 | e714 | 1fd7 | 8e3a | 988c | 33ff |
| 0x3415, 0x3415, 0x66 | 18f2 | e3c1 | 0747 | 8d84 | 977c | 6e45 |

[检查器](../../scripts/benchmarks/check_coremark.py)核对参数、已知 CRC、迭代次数、目标打印时间和 RTL 周期，另以主机 GCC 编译上游 POSIX 移植，核对相同次数的全部五项 CRC。主机执行只用于产生校验值。计时窗口内，三种流水线配置的两个种子均退休 0 条 DIV、DIVU、REM 或 REMU，因此无法用这组 CoreMark 数据选择除法配置。

## 除法微基准

[单独的汇编程序](../../software/benchmarks/coremark/division.S)循环 64 次，每次执行 DIV、REM、DIVU、REMU 并逐一检查结果。使用同一位模式的有符号和无符号操作数，除数为 37。计时区间共退休 641 条，其中 256 条除法或求余。下表包含循环、比较、跳转和测量开销。这些周期独立于 CoreMark。

| 核 | 单周期 | 多周期 | 流水线 1 步 | 流水线 2 步 | 流水线 4 步 |
|---|---:|---:|---:|---:|---:|
| 周期 | 641 | 11,911 | 9,853 | 5,757 | 3,709 |

流水线从 1 步到 2 步每条少 16 拍，从 2 步到 4 步再少 8 拍。未据此改变 DIV_STEPS 默认值。还需结合目标负载的除法占比、实现频率和资源做取舍。

## 端口、计数与边界

- [启动代码](../../software/benchmarks/coremark/start.S)初始化 16 字节对齐的栈，清零 BSS，调用 main，写退出码后执行 EBREAK。[链接脚本](../../software/benchmarks/coremark/link.ld)断言入口为 0、数据起点为 0x10000，至少留出 8 KiB 栈。构建关闭 GNU build ID，防止注记将入口后移。两份小端 32 位字镜像分别预加载代码与数据，常量和已初始化全局数据放在 DMEM。
- [仿真平台](../../verification/benchmarks/coremark/coremark_tb.sv)直接实例化各核和原有存储器。0x10000–0x17eff 为数据，最后 256 字节由测试平台独占。该选择沿用三核的地址检查，不启用 Lab02 预留的 0x10000000 窗口。MMIO 只允许对齐的 32 位操作，非法访问立即失败。同步端口锁存响应选择和采样值，单周期端口组合读。MMIO 访问不写 RAM。

| 地址 | 方向 | [裸机移植](../../software/benchmarks/coremark/core_portme.c)使用方式 |
|---|---|---|
| 0x17f00 | 读 | 自由运行的 32 位周期计数器 |
| 0x17f04 | 读 | 目标频率 Hz |
| 0x17f08 | 读 | 迭代次数 |
| 0x17f0c | 读 | 种子 1 和 2，种子 3 固定为 0x66 |
| 0x17f10 | 写 | 输出字符的低 8 位 |
| 0x17f14 | 写 | main 退出码，要求仅写一次且为 0 |

[监测器](../../verification/benchmarks/coremark/main.cpp)要求恰好两次计时器读请求和两次对应退休，比较请求间隔、退休间隔和软件打印的 ticks。上限 40 亿拍，避免计数器回绕。计数从首个计时读退休沿开始，到第二个退休沿之前结束。CPI 为周期数除以退休数，IPC 为其倒数。只有正常 EBREAK 停机才接受结果。

原始日志末行的四个事件计数依次为 MDU 等待、数据访存等待、load-use 等待、重定向。事件允许与退休或其他事件重叠。多周期取 MDU_WAIT 与读请求、读捕获状态，流水线取 EX 等待 MDU、MEM 有效但尚无输出、ID/EX 负载依赖和重定向信号。未接入的事件为 0。最后五个数只统计无退休拍，按上述顺序优先归入第一个命中项，余下归入 other。各桶与退休数之和必须等于计时周期数。这种分类描述采样沿的状态，不能把后续所有气泡精确归因到某次分支。

## 验收证据和限制

- 两轮完整仿真分别位于 `build/coremark/full.bnxhj6BK` 和 `build/coremark/full.21aAE42E`。第二轮由 `make coremark` 运行，退出码 0。两轮的 IMEM、DMEM、十份种子日志、五份结果 JSON、五份除法日志和汇总表逐字节一致。两轮 ELF 仅有 6 个字节不同，均为符号字符串表中 GCC 临时对象文件名的随机字符。
- 本目录的 console.txt、config.txt、summary.tsv 和 runs 下各核的 performance.txt、validation.txt、result.json 均逐字节复制自第二轮对应目录。各核 division.txt 来自该轮 division 目录下同名配置的 .txt 文件。进入本报告目录后运行 `sha256sum -c evidence.sha256` 可复查全部归档证据。
- 首次调试时 GNU build ID 使入口偏移，修复并增加链接断言后才开始长仿真。之后对空缓存测试发现 POSIX 参考端还需 core_portme_posix_overrides.h，已补到下载和校验清单。恢复普通 make 默认执行 sim。用空缓存重新获取源码，复跑全部五个配置的 Debug Run，并重校两组长仿真日志。镜像和结果均一致。
- Verilator 编译日志保留既有 RTL 的宽度截断与扩展、无符号边界比较、组合逻辑重复求值提示（WIDTHTRUNC、WIDTHEXPAND、UNSIGNED、UNOPTFLAT）。本轮未修改生产 RTL。额外用 Icarus 11.0 对照三核一次性能迭代的 Debug Run，打印内容一致，均退休 309,717 条，周期分别为 309,717、1,705,481 和 596,173。五种配置的除法微基准周期亦一致。完整长仿真仅用 Verilator。
- 原有三核 `make test` 均通过。正式模式下用多周期核仅跑一次迭代，程序因时长不足返回非零。对日志副本分别改变参数、已知 CRC、最终 CRC、计时和周期分桶，检查器均拒绝接受。未重跑所有历史回归或综合。

CoreMark® 为 EEMBC 的注册商标。上游[使用声明](https://github.com/eembc/coremark/blob/96a71e474305e2ba177bcc5427a46f5429582bc8/LICENSE.md)随下载源码保留。
