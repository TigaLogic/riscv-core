# instruction_memory_adapter（03.13）取指存储器适配器

[RTL](../../../../../rtl/cores/rv32/pipeline5/memory/instruction_memory_adapter.sv) · [自检](../../../../../verification/cores/pipeline5/tb/instruction_memory_adapter_tb.sv) · [运行脚本](../../../../../scripts/simulation/pipeline5/run_instruction_memory_adapter.sh)

适配器连接 fetch_stage 与 Lab 02 的 synchronous_instruction_memory。IMEM_BASE 默认 0，IMEM_ADDR_WIDTH 默认 13（8192 字），地址为字节地址。

- 每个被接受的请求按序返回一次响应，最早次拍。响应受阻时 ROM 不使能，输出保持。取走响应的同拍可接受新请求，连续取指每拍一条。
- 错位或越界地址不使能 ROM，返回 rsp_error=1，此时 rsp_instr 无意义。顺序预取越过程序或窗口末端时，错误只随指令传递，到达 WB 才成为故障。
- 同步低有效复位取消在途响应。

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_instruction_memory_adapter.sh`。

运行目录 build/instruction_memory_adapter/run.Rh0JNoD6，退出码 0。Icarus 与 XSim 2024.1.1 计数一致，adapter_sim.wdb 非空。每个窗口 8 字，随机 4,000 拍，含周期性复位、随机背压和连续取指段。

| IMEM_BASE | 接受 | 返回 | 错误请求 | 响应受阻拍 |
|---|---:|---:|---:|---:|
| 0x00000000 | 2,101 | 2,092 | 1,092 | 1,246 |
| 0x00000100 | 2,055 | 2,047 | 1,066 | 1,310 |
| 0xffffffe0 | 2,101 | 2,094 | 1,080 | 1,239 |

接受与返回之差为复位取消或结束时仍在途的请求。xc7z020clg400-1 独立综合结果见[整核记录](../rv32im_pipeline_core/verification.md#综合)。
