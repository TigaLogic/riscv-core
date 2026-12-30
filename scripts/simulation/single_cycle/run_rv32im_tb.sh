#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32im_core/logs"
mkdir -p "$build_dir/rv32im_core/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32im_core/iverilog/run.XXXXXXXX")"
cd "$run_dir"
mkdir -p verification/programs
cp "$repo_dir/software/tests/single_cycle/rv32im_core_test.hex" "$repo_dir/software/tests/single_cycle/rv32im_core_expected.txt" verification/programs/
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/single_cycle/rtl.f"
iverilog -g2012 -Wall -s rv32im_system_top_tb -o rv32im_system_top_tb.vvp \
    "${sources[@]}" \
    "$repo_dir/verification/cores/single_cycle/tb/rv32im_system_top_tb.sv" 2>&1 | tee iverilog_compile.log
vvp rv32im_system_top_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..0271}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 271 RV32IM system checks passed.' iverilog_sim.log
test -s rv32im_system_top_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
