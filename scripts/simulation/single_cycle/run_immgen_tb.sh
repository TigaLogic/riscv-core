#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/immediate_generator/logs"
mkdir -p "$build_dir/immediate_generator/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/immediate_generator/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s immediate_generator_tb -o immediate_generator_tb.vvp \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/immediate_generator_tb.sv" 2>&1 | tee iverilog_compile.log
vvp immediate_generator_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {001..205}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 205 immediate generator checks passed.' iverilog_sim.log
test -s immediate_generator_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
