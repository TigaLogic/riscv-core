#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/rv32im_core/logs/decoder"
mkdir -p "$arch_dir/build/rv32im_core/decoder/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/rv32im_core/decoder/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s rv32im_instruction_decoder_tb -o rv32im_instruction_decoder_tb.vvp \
    "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/mdu_op_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/rtl/core/rv32im_instruction_decoder.sv" \
    "$arch_dir/verification/tb/rv32im_instruction_decoder_tb.sv" 2>&1 | tee iverilog_compile.log
vvp rv32im_instruction_decoder_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..2329}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 2329 RV32IM instruction decoder checks passed.' iverilog_sim.log
test -s rv32im_instruction_decoder_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
