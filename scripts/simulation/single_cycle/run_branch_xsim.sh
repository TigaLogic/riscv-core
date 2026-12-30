#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/branch_unit/logs"
mkdir -p "$build_dir/branch_unit/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/branch_unit/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/cores/rv32/single_cycle/core/branch_unit.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/branch_unit_tb.sv" -log xvlog.log
xelab branch_unit_tb -debug typical -s branch_unit_tb_sim -log xelab.log
xsim branch_unit_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/branch_wave.tcl" \
    -wdb branch_unit_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..1040}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 1040 branch unit checks passed.' xsim.log
test -s branch_unit_tb.wdb
test -s branch_unit_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/branch_unit_tb.wdb" "$run_dir/branch_unit_tb.wcfg"
