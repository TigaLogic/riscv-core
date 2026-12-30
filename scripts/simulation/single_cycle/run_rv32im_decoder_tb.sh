#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32im_core/logs/decoder"
mkdir -p "$build_dir/rv32im_core/decoder/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32im_core/decoder/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s rv32im_instruction_decoder_tb -o rv32im_instruction_decoder_tb.vvp \
    "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/common/packages/mdu_op_pkg.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/decoder/rv32im_instruction_decoder.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/rv32im_instruction_decoder_tb.sv" 2>&1 | tee iverilog_compile.log
vvp rv32im_instruction_decoder_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..2329}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 2329 RV32IM instruction decoder checks passed.' iverilog_sim.log
test -s rv32im_instruction_decoder_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
