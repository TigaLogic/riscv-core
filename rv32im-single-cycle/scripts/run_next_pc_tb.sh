#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/next_pc_logic/logs"
mkdir -p "$arch_dir/build/next_pc_logic/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/next_pc_logic/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s next_pc_logic_tb -o next_pc_logic_tb.vvp \
    "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/rtl/core/branch_unit.sv" \
    "$arch_dir/rtl/core/next_pc_logic.sv" \
    "$arch_dir/verification/tb/next_pc_logic_tb.sv" 2>&1 | tee iverilog_compile.log
vvp next_pc_logic_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..0045}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 45 next PC logic checks passed.' iverilog_sim.log
test -s next_pc_logic_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
