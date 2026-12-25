#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/instruction_decoder/logs"
mkdir -p "$arch_dir/build/instruction_decoder/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/instruction_decoder/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s instruction_decoder_tb -o instruction_decoder_tb.vvp \
    "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/verification/tb/instruction_decoder_tb.sv" 2>&1 | tee iverilog_compile.log
vvp instruction_decoder_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..2318}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 2318 instruction decoder checks passed.' iverilog_sim.log
test -s instruction_decoder_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
