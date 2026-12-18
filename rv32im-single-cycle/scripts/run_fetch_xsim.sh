#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/instruction_fetch/logs"
mkdir -p "$arch_dir/build/instruction_fetch/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/instruction_fetch/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

mkdir -p verification/data
cp "$arch_dir/verification/data/"{imem_test.hex,imem_small_test.hex} verification/data/
xvlog -sv "$arch_dir/rtl/core/program_counter.sv" \
    "$arch_dir/rtl/core/instruction_fetch.sv" \
    "$arch_dir/rtl/memory/instruction_memory.sv" \
    "$arch_dir/rtl/top/instruction_fetch_top.sv" \
    "$arch_dir/verification/tb/instruction_fetch_tb.sv" -log xvlog.log
xelab instruction_fetch_tb -debug typical -s instruction_fetch_tb_sim -log xelab.log
xsim instruction_fetch_tb_sim -tclbatch "$arch_dir/scripts/fetch_wave.tcl" \
    -wdb instruction_fetch_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {001..314}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 314 instruction fetch checks passed.' xsim.log
test -s instruction_fetch_tb.wdb
test -s instruction_fetch_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/instruction_fetch_tb.wdb" "$run_dir/instruction_fetch_tb.wcfg"
