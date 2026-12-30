#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/instruction_fetch/logs"
mkdir -p "$build_dir/instruction_fetch/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/instruction_fetch/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

mkdir -p verification/data
cp "$repo_dir/verification/cores/single_cycle/data/"{imem_test.hex,imem_small_test.hex} verification/data/
iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s instruction_fetch_tb -o instruction_fetch_tb.vvp \
    "$repo_dir/rtl/common/frontend/program_counter.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/instruction_fetch.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/instruction_memory.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/instruction_fetch_tb.sv" 2>&1 | tee iverilog_compile.log
vvp instruction_fetch_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {001..314}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 314 instruction fetch checks passed.' iverilog_sim.log
test -s instruction_fetch_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
