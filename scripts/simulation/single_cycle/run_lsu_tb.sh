#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/load_store_unit/logs"
mkdir -p "$build_dir/load_store_unit/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/load_store_unit/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s load_store_unit_tb -o load_store_unit_tb.vvp \
    "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/rtl/common/alu/alu.sv" \
    "$repo_dir/rtl/common/lsu/load_store_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/load_store_unit_tb.sv" 2>&1 | tee iverilog_compile.log
vvp load_store_unit_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..0950}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 950 load/store unit checks passed.' iverilog_sim.log
test -s load_store_unit_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
