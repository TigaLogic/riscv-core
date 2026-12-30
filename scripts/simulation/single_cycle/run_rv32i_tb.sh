#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32i_core/logs"
mkdir -p "$build_dir/rv32i_core/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32i_core/iverilog/run.XXXXXXXX")"
cd "$run_dir"
mkdir -p verification/programs
cp "$repo_dir/software/tests/single_cycle/rv32i_core_test.hex" "$repo_dir/software/tests/single_cycle/rv32i_core_expected.txt" verification/programs/
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s rv32i_system_top_tb -o rv32i_system_top_tb.vvp \
    "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/core_status_pkg.sv" \
    "$repo_dir/rtl/common/frontend/program_counter.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/register_file/register_file.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/rtl/common/alu/alu.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/branch_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/next_pc_logic.sv" \
    "$repo_dir/rtl/common/lsu/load_store_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/rv32i_core.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/instruction_memory.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/rv32i_system_top_tb.sv" 2>&1 | tee iverilog_compile.log
vvp rv32i_system_top_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..0232}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 232 RV32I system checks passed.' iverilog_sim.log
test -s rv32i_system_top_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
