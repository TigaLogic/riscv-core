# pipeline_register 独立验证

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_pipeline_register.sh`。默认 WIDTH=64，测试平台以独立队列模型在时钟沿前检查可用空间和旧输出，沿后检查新占用和数据。周期性复位和 flush 覆盖背压中的取消。输入载荷每周期变化以检查被阻塞的槽不会误采样。

Icarus 和 Vivado 2024.1.1 XSim 均输出 PASS: pipeline_register 1024 cycles。沙箱内两次 XSim 启动发生 Tcl 异常，沙箱外使用 batch 重跑通过。WDB 非空。Vivado 独立综合 xc7z020clg400-1 使用 4 LUT、65 FF、0 BRAM、0 DSP。唯一警告 Synth 8-7080 表示未满足并行综合条件。未执行布局布线或时序分析。

本地证据在 build/pipeline_register 下，包括 iverilog.log、xvlog.log、xelab.log、xsim.log、slot_sim.wdb、vivado.log、utilization.rpt。仅验证单个槽，四级连接及真实指令载荷待集成。
