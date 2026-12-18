#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/program_counter/logs"
mkdir -p "$arch_dir/build/program_counter/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/program_counter/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s program_counter_tb -o program_counter_tb.vvp \
    "$arch_dir/rtl/core/program_counter.sv" \
    "$arch_dir/verification/tb/program_counter_tb.sv" 2>&1 | tee iverilog_compile.log
vvp program_counter_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {01..33}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 33 program counter checks passed.' iverilog_sim.log
test -s program_counter_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
