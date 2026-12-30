#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/next_pc_logic/logs"
mkdir -p "$build_dir/next_pc_logic/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/next_pc_logic/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/rtl/common/alu/alu.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/branch_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/next_pc_logic.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/next_pc_logic_tb.sv" -log xvlog.log
xelab next_pc_logic_tb -debug typical -s next_pc_logic_tb_sim -log xelab.log
xsim next_pc_logic_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/next_pc_wave.tcl" \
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
