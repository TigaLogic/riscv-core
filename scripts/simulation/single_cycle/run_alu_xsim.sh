#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/alu/logs"
mkdir -p "$build_dir/alu/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/alu/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/alu/alu.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/alu_tb.sv" -log xvlog.log
xelab alu_tb -debug typical -s alu_tb_sim -log xelab.log
xsim alu_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/alu_wave.tcl" \
    -wdb alu_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..1534}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 1534 ALU checks passed.' xsim.log
test -s alu_tb.wdb
test -s alu_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/alu_tb.wdb" "$run_dir/alu_tb.wcfg"
