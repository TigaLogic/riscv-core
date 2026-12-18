#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/program_counter/logs"
mkdir -p "$arch_dir/build/program_counter/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/program_counter/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/rtl/core/program_counter.sv" \
    "$arch_dir/verification/tb/program_counter_tb.sv" -log xvlog.log
xelab program_counter_tb -debug typical -s program_counter_tb_sim -log xelab.log
xsim program_counter_tb_sim -tclbatch "$arch_dir/scripts/pc_wave.tcl" \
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
