[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 03 · RV32IM five-stage pipeline

> Historical import note. The status and commands below predate the move. See the [pipeline manual](../../README.md) for current entry points.

**DESIGNED** · Formal integration pending. The untracked pipeline workspace (`rv32im-pipeline/`) already contains stages, an integrated CPU, a board wrapper and experiment reports. Review its provenance and results before importing any files.

1. Freeze the [Lab 02 reference model](../../../../verification/cores/multi_cycle/reference/rv32im.py), retirement fields, reset vector and memory map.
2. Review IF/ID/EX/MEM/WB valid, hold and flush priorities with synchronous memories and a blocking MDU. Check forwarding, load-use, wrong-path stores and fault drain.
3. Reconcile the existing work with the interfaces. Qualify directed programs against Lab 02 and randomized programs against the model. Route and validate the board separately.

The reserved command `make sim CORE=pipeline5` exits with NOT IMPLEMENTED.

## Pre-migration workspace record

The existing pipeline note below is preserved for review. The roadmap tracks formal Lab 03 status.

| Workspace | Prior note |
|---|---|
| RV32IM pipeline (`rv32im-pipeline/`) | Five-stage design documented. Control, forwarding, ID hazard detection and branch flush passed variable-latency load-use, false dependency, wrong-path, drain and fault-stop checks. The RV32I core matches the multi-cycle core on 49 programs. With the MDU connected, 154 directed RV32IM programs, including 46 riscv-tests, and 200 random programs match the reference model. Seven checked XSim waveforms and a first-mismatch replay are available. The PYNQ-Z2 design is routed and meets 50 MHz. Board validation is pending. The current target is 50 MHz. |
