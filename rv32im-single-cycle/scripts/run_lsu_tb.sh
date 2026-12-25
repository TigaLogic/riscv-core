#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/load_store_unit/logs"
mkdir -p "$arch_dir/build/load_store_unit/iverilog" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/load_store_unit/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s load_store_unit_tb -o load_store_unit_tb.vvp \
    "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/rtl/core/load_store_unit.sv" \
    "$arch_dir/rtl/memory/data_memory.sv" \
    "$arch_dir/verification/tb/load_store_unit_tb.sv" 2>&1 | tee iverilog_compile.log
vvp load_store_unit_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..0950}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 950 load/store unit checks passed.' iverilog_sim.log
test -s load_store_unit_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done
