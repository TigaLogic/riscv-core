#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/branch_unit/logs"
mkdir -p "$arch_dir/build/branch_unit/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/branch_unit/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/rtl/core/branch_unit.sv" \
    "$arch_dir/verification/tb/branch_unit_tb.sv" -log xvlog.log
xelab branch_unit_tb -debug typical -s branch_unit_tb_sim -log xelab.log
xsim branch_unit_tb_sim -tclbatch "$arch_dir/scripts/branch_wave.tcl" \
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
