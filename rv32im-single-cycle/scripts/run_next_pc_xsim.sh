#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/next_pc_logic/logs"
mkdir -p "$arch_dir/build/next_pc_logic/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/next_pc_logic/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/rtl/core/branch_unit.sv" \
    "$arch_dir/rtl/core/next_pc_logic.sv" \
    "$arch_dir/verification/tb/next_pc_logic_tb.sv" -log xvlog.log
xelab next_pc_logic_tb -debug typical -s next_pc_logic_tb_sim -log xelab.log
xsim next_pc_logic_tb_sim -tclbatch "$arch_dir/scripts/next_pc_wave.tcl" \
    -wdb next_pc_logic_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..0045}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 45 next PC logic checks passed.' xsim.log
test -s next_pc_logic_tb.wdb
test -s next_pc_logic_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/next_pc_logic_tb.wdb" "$run_dir/next_pc_logic_tb.wcfg"
