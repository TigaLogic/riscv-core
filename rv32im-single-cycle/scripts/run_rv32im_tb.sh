#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/rv32im_core/logs"
mkdir -p "$arch_dir/build/rv32im_core/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/rv32im_core/iverilog/run.XXXXXXXX")"
cd "$run_dir"
mkdir -p verification/programs
cp "$arch_dir/verification/programs/rv32im_core_test.hex" "$arch_dir/verification/programs/rv32im_core_expected.txt" verification/programs/
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s rv32im_system_top_tb -o rv32im_system_top_tb.vvp \
    "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/rtl/core/mdu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/core_status_pkg.sv" \
    "$arch_dir/rtl/core/program_counter.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/rtl/core/rv32im_instruction_decoder.sv" \
    "$arch_dir/../common/rtl/register_file.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/rtl/core/mdu.sv" \
    "$arch_dir/rtl/core/branch_unit.sv" \
    "$arch_dir/rtl/core/next_pc_logic.sv" \
    "$arch_dir/rtl/core/load_store_unit.sv" \
    "$arch_dir/rtl/core/rv32im_core.sv" \
    "$arch_dir/rtl/memory/instruction_memory.sv" \
    "$arch_dir/rtl/memory/data_memory.sv" \
    "$arch_dir/rtl/top/rv32im_system_top.sv" \
    "$arch_dir/verification/tb/rv32im_system_top_tb.sv" 2>&1 | tee iverilog_compile.log
vvp rv32im_system_top_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..0271}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 271 RV32IM system checks passed.' iverilog_sim.log
test -s rv32im_system_top_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
