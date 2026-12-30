#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/load_store_unit/logs"
mkdir -p "$build_dir/load_store_unit/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/load_store_unit/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/rtl/common/alu/alu.sv" \
    "$repo_dir/rtl/common/lsu/load_store_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/load_store_unit_tb.sv" -log xvlog.log
xelab load_store_unit_tb -debug typical -s load_store_unit_tb_sim -log xelab.log
xsim load_store_unit_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/lsu_wave.tcl" \
    -wdb load_store_unit_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..0950}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 950 load/store unit checks passed.' xsim.log
test -s load_store_unit_tb.wdb
test -s load_store_unit_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/load_store_unit_tb.wdb" "$run_dir/load_store_unit_tb.wcfg"
