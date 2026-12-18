#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/branch_unit/logs"
mkdir -p "$arch_dir/build/branch_unit/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/branch_unit/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s branch_unit_tb -o branch_unit_tb.vvp \
    "$arch_dir/rtl/core/branch_unit.sv" \
    "$arch_dir/verification/tb/branch_unit_tb.sv" 2>&1 | tee iverilog_compile.log
vvp branch_unit_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..1040}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 1040 branch unit checks passed.' iverilog_sim.log
test -s branch_unit_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
