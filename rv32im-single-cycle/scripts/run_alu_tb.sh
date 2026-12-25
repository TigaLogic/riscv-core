#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/alu/logs"
mkdir -p "$arch_dir/build/alu/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/alu/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s alu_tb -o alu_tb.vvp \
    "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/verification/tb/alu_tb.sv" 2>&1 | tee iverilog_compile.log
vvp alu_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..1534}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 1534 ALU checks passed.' iverilog_sim.log
test -s alu_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
