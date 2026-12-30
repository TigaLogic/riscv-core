#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/immediate_generator/logs"
mkdir -p "$build_dir/immediate_generator/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/immediate_generator/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/immediate_generator_tb.sv" -log xvlog.log
xelab immediate_generator_tb -debug typical -s immediate_generator_tb_sim -log xelab.log
xsim immediate_generator_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/immgen_wave.tcl" \
    -wdb immediate_generator_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {001..205}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 205 immediate generator checks passed.' xsim.log
test -s immediate_generator_tb.wdb
test -s immediate_generator_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/immediate_generator_tb.wdb" "$run_dir/immediate_generator_tb.wcfg"
