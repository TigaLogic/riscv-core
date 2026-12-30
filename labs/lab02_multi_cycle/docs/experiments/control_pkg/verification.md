# control_pkg — Step 01 验证记录

从仓库根目录执行，脚本按自身位置解析两份清单，单次运行独占 build/multi_cycle/control_pkg/<sim>/run.XXXXXXXX。通过条件为各阶段退出码为 0、无错误或警告、仿真日志含完整 PASS 行。

```bash
bash scripts/simulation/multi_cycle/run_control_pkg_tb.sh xsim
bash scripts/simulation/multi_cycle/run_control_pkg_tb.sh iverilog
```

| 工具 | 阶段 | 最终结果 | 本次 build/legacy/multi_cycle/control_pkg/ 下的日志 |
|---|---|---|---|
| Vivado XSim 2024.1.1 | xvlog -sv、xelab、xsim | PASS，退出码 0 | xsim/run.hz645eFl/{xvlog,xelab,xsim}.log |
| Icarus Verilog 11.0 | iverilog -g2012 -Wall、vvp | PASS，退出码 0 | iverilog/run.o8hk4UEp/{compile,simulation}.log |

两份最终日志均包含 `PASS: control_pkg contract checks`。首次在沙箱内启动 XSim 时编译和展开成功，加载仿真内核报 `ERROR: unexpected exception when evaluating tcl command`。改为 Tcl batch 仍复现。相同脚本在沙箱外通过，加入字段级检查后再次通过。原始日志位于本地忽略目录。

[自检平台](../../../../../verification/cores/multi_cycle/tb/control_pkg_tb.sv) 展开八个仅有端口的验证声明，检查默认配置与 M 覆盖、局部地址宽度、六个 packed 类型宽度、选择器和字段位置、20 个状态编码、11 个原因码、Lab 01 ALU/立即数/MDU 操作编码以及提交序号与高字节写通道。仿真在零时刻结束。没有时钟激励、CPU 行为或时序测量。控制包没有可综合的独立硬件顶层，综合、实现、上板和 CoreMark 均未执行。
