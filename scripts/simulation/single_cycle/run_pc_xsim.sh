#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/program_counter/logs"
mkdir -p "$build_dir/program_counter/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/program_counter/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/frontend/program_counter.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/program_counter_tb.sv" -log xvlog.log
xelab program_counter_tb -debug typical -s program_counter_tb_sim -log xelab.log
xsim program_counter_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/pc_wave.tcl" \
    -wdb program_counter_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {01..33}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 33 program counter checks passed.' xsim.log
test -s program_counter_tb.wdb
test -s program_counter_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/program_counter_tb.wdb" "$run_dir/program_counter_tb.wcfg"
