# fetch_stage（IF）03.4 验证记录

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv) · [自检平台](../../../../../verification/cores/pipeline5/tb/fetch_stage_tb.sv) · [运行脚本](../../../../../scripts/simulation/pipeline5/run_fetch_stage.sh)

## 接口及集成

RESET_PC 默认 0。同步低有效 rst_n 同时取消核与存储器侧所有事务。请求携带 32 位字节 PC，req_valid 与 req_ready 同时有效时采样。外部存储器需按顺序对每次握手返回一次 rsp_instr 与 rsp_error，最早次拍返回，阻塞期间保持。错误检查由存储器侧提供。out_valid 与 out_ready 同时有效时向 IF/ID 交付 out_pc、out_instr 和 out_error。redirect_valid 同拍取消输出，redirect_pc 为新字节地址。连续重定向采用最新目标。

两个槽共用读请求和返回缓存的容量。tail 记录下一项请求 PC，fill 将正确路径返回值按序填入对应位置，head 指向下一条待消费指令。每次成功发出正常请求才将 PC 加四。受阻的请求保持地址。重定向时清空已返回项，stale 记录旧请求剩余响应数量，旧响应先排空。已展示且受阻的旧请求即便在多次重定向后也保持到握手，再将对应响应丢弃。错误位与指令一起取消。

| 周期 | 同步读取、无停顿时的行为 |
|---|---|
| N | 接受 PC 0 |
| N+1 | 捕获 PC 0 的 BRAM 数据，接受 PC 4 |
| N+2 | 输出 PC 0，捕获 PC 4 的数据，同时接受 PC 8 |
| N+3 | 输出 PC 4，继续每拍交付一项 |

ready 可从下游经 pop 影响请求有效位，接入存储器时需检查组合路径。Lab 02 ROM 保持输出至下次读使能，系统适配层须生成对应的响应有效位并检查范围和对齐。当前仅在测试平台接入 ROM。

## 实测

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_fetch_stage.sh`。脚本依次检查 Icarus、XSim 的编译、展开、运行和 PASS 标记，检查波形，再做独立综合。输出在 build/legacy/pipeline5/fetch_stage/run.RzdRl1sB 下，包含 compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log、fetch_sim.wdb、vivado.log 和 utilization.rpt。

- 前段使用 Lab 02 的 synchronous_instruction_memory，连续 29 个周期要求每拍发出请求并交付指令。后段以有序总线模型注入延迟、背压、错误、重复重定向及复位。独立队列分别跟踪总线请求和正确路径，检查 PC、指令、错误位、容量和受阻稳定性。
- 首轮在周期 34 发现测试平台切换模型时按当前周期重算旧响应错误位。修正为由请求地址决定，保证同一事务错误属性固定。两种模拟器各运行 2,048 周期，交付 711 项，其中 149 项携带预期错误，23 个受阻后失效的请求随后被接受。旧路径响应未进入正确路径输出。
- Vivado 2024.1.1，xc7z020clg400-1，独立综合 153 LUT、75 FF、0 BRAM、0 DSP。Synth 8-7080 表示并行综合条件未满足。ROM 属于测试平台。整核时序、布线、板测待执行。
