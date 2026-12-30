[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 03 · RV32IM 五级流水线

> 历史接入说明。以下状态和命令反映迁移前的工作树，当前入口见[流水线手册](../../README.zh-CN.md)。

**DESIGNED** · 等待正式接入。未跟踪的流水线工作区 (`rv32im-pipeline/`) 已包含各级、整核、板级封装与实验记录。导入前先审查其来源和验证范围。

1. 冻结 [Lab 02 参考模型](../../../../verification/cores/multi_cycle/reference/rv32im.py)、提交字段、复位 PC 和存储器映射。
2. 结合同步存储器与阻塞 MDU，核对 IF/ID/EX/MEM/WB 有效、保持、冲刷的优先级，检查前递、load-use、错误路径写存储器与故障排空。
3. 对照接口评审已有代码，以 Lab 02 比较定向程序，以参考模型比较随机程序。独立执行布线和板级验证。

预留命令 `make sim CORE=pipeline5` 返回 NOT IMPLEMENTED 并以非零退出。

## 迁移前工作区记录

以下为用户工作区中已有的流水线说明，保留供审核。正式 Lab 03 状态以路线表为准。

| 工作区 | 历史说明 |
|---|---|
| RV32IM 流水线 (`rv32im-pipeline/`) | 五级架构已设计，流水控制、前递、ID 冒险检测和分支冲刷已通过可变延迟 load-use、假依赖、错误路径、排空和故障停止检查。RV32I 整核在 49 个程序上与多周期核退休一致。MDU 已接入，154 个 RV32IM 定向程序（含 46 个 riscv-tests）和 200 个随机程序与参考模型一致，并提供七类 XSim 波形和首个失配重放。PYNQ-Z2 板级布线满足 50 MHz，板测待完成。当前目标 50 MHz。 |
