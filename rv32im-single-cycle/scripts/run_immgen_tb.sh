#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/immediate_generator/logs"
mkdir -p "$arch_dir/build/immediate_generator/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/immediate_generator/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s immediate_generator_tb -o immediate_generator_tb.vvp \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/verification/tb/immediate_generator_tb.sv" 2>&1 | tee iverilog_compile.log
vvp immediate_generator_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {001..205}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 205 immediate generator checks passed.' iverilog_sim.log
test -s immediate_generator_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
