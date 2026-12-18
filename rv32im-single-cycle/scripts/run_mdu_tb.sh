#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/mdu/logs"
mkdir -p "$arch_dir/build/mdu/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/mdu/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s mdu_tb -o mdu_tb.vvp \
    "$arch_dir/rtl/core/mdu_op_pkg.sv" \
    "$arch_dir/rtl/core/mdu.sv" \
    "$arch_dir/verification/tb/mdu_tb.sv" 2>&1 | tee iverilog_compile.log
vvp mdu_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..6181}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 6181 MDU checks passed.' iverilog_sim.log
test -s mdu_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
