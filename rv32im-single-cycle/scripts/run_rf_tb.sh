#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/register_file/logs"
mkdir -p "$arch_dir/build/register_file/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/register_file/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s register_file_tb -o register_file_tb.vvp \
    "$arch_dir/../common/rtl/register_file.sv" \
    "$arch_dir/verification/tb/register_file_tb.sv" 2>&1 | tee iverilog_compile.log
vvp register_file_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..1114}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 1114 register file checks passed.' iverilog_sim.log
test -s register_file_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
