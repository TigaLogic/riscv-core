#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/instruction_fetch/logs"
mkdir -p "$arch_dir/build/instruction_fetch/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/instruction_fetch/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

mkdir -p verification/data
cp "$arch_dir/verification/data/"{imem_test.hex,imem_small_test.hex} verification/data/
iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s instruction_fetch_tb -o instruction_fetch_tb.vvp \
    "$arch_dir/rtl/core/program_counter.sv" \
    "$arch_dir/rtl/core/instruction_fetch.sv" \
    "$arch_dir/rtl/memory/instruction_memory.sv" \
    "$arch_dir/rtl/top/instruction_fetch_top.sv" \
    "$arch_dir/verification/tb/instruction_fetch_tb.sv" 2>&1 | tee iverilog_compile.log
vvp instruction_fetch_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {001..314}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 314 instruction fetch checks passed.' iverilog_sim.log
test -s instruction_fetch_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
