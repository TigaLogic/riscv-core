# 工作树迁移映射

基准是 [Step 00](repository_audit.md) 固定的本地工作树。详见[逐文件源路径、目标路径、SHA-256 与权限](../../reports/restructuring/files.tsv)。Lab01 和 Lab02 从旧架构目录到现有路径的变化早于本轮，见[首次迁移记录](../development/repository_architecture.md)。二者的硬件、测试、程序和 Lab 文档本轮均未移动。保留已有 verification/cores 命名，避免改动两个已运行的核及其历史脚本。

| 原路径 | 当前路径 | 说明 |
|---|---|---|
| rv32im-pipeline/rtl/{core,memory,top} | [rtl/cores/rv32/pipeline5](../../rtl/cores/rv32/pipeline5/) | 保留原内部层次，板顶单列 |
| rv32im-pipeline/rtl/top/pynq_z2_pipeline_top.sv | [板顶](../../fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv) | 使用 [Lab02 XDC](../../fpga/pynq_z2/constraints/multi_cycle/pynq_z2.xdc) |
| rv32im-pipeline/{README*,docs} | [Lab03](../../labs/lab03_five_stage_pipeline/) | 调整链接与根目录命令，保留历史数据和计划 |
| labs/lab03_pipeline5/README* | [接入前说明](../../labs/lab03_five_stage_pipeline/docs/import/) | 保存独立副本，调整相对链接 |
| rv32im-pipeline/verification/{tb,assertions} | [verification/cores/pipeline5](../../verification/cores/pipeline5/) | 监视器和 TB 原样迁移 |
| rv32im-pipeline/verification/programs | [software/tests/pipeline5](../../software/tests/pipeline5/) | 同样的相对深度，Python 导入无需修改 |
| rv32im-pipeline/scripts/*.f | [configs/pipeline5](../../configs/pipeline5/) | 以仓库根为基准，保持编译顺序 |
| rv32im-pipeline/scripts 下单元、回归和综合入口 | [单元](../../scripts/simulation/pipeline5/) · [回归与波形](../../scripts/regression/pipeline5/) · [综合](../../scripts/synthesis/pipeline5/) | 文件名、参数、检查门槛不变 |
| rv32im-pipeline/scripts 下板级与路径分组脚本 | [fpga/pynq_z2/scripts/pipeline5](../../fpga/pynq_z2/scripts/pipeline5/) | 继续使用原时钟、ROM 生成、布局布线和网表自检 |
| rv32im-pipeline/build | build/legacy/pipeline5 | 含旧证据和本轮基线输出。历史实验中相对原核目录的 build/ 按此映射。生成工程的绝对路径保留原貌 |

原 165 个流水线输入与 2 个接入说明均来自本地未提交内容，逐文件校验后用文件系统重命名，保持 Git 索引不变。原目录命令改用表中同名脚本或根 Make 入口。新输出在 build/pipeline5、build/pynq_z2/pipeline5 下。旧位流以[原路径与哈希](../../reports/restructuring/baseline/prior_bits.txt)识别。根目录原有 Git 差异与本次改动以逐文件清单为界。

本次基线重放生成的 first_mismatch/run.G9dfSad8 内 18 个绝对符号链接随归档改为相对目标，全部能解析。原工作区的 34,995 个流水线构建文件逐字节复核。旧工程中的绝对路径只保留为运行记录，复现应从当前源表重新生成工程。
