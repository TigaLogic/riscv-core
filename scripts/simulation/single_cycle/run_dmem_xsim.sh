#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/data_memory/logs"
mkdir -p "$build_dir/data_memory/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/data_memory/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/data_memory_tb.sv" -log xvlog.log
xelab data_memory_tb -debug typical -s data_memory_tb_sim -log xelab.log
xsim data_memory_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/dmem_wave.tcl" \
    -wdb data_memory_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..2753}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 2753 data memory checks passed.' xsim.log
test -s data_memory_tb.wdb
test -s data_memory_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/data_memory_tb.wdb" "$run_dir/data_memory_tb.wcfg"
