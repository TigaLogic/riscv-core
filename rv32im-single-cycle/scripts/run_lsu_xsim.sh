#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/load_store_unit/logs"
mkdir -p "$arch_dir/build/load_store_unit/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/load_store_unit/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/rtl/core/load_store_unit.sv" \
    "$arch_dir/rtl/memory/data_memory.sv" \
    "$arch_dir/verification/tb/load_store_unit_tb.sv" -log xvlog.log
xelab load_store_unit_tb -debug typical -s load_store_unit_tb_sim -log xelab.log
xsim load_store_unit_tb_sim -tclbatch "$arch_dir/scripts/lsu_wave.tcl" \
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
