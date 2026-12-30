#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/instruction_memory/logs"
mkdir -p "$build_dir/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

# Preserve the testbench's relative initialization paths in the run directory.
mkdir -p verification
cp -r "$repo_dir/verification/cores/single_cycle/data" verification/
xvlog -sv "$repo_dir/rtl/cores/rv32/single_cycle/memory/instruction_memory.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/instruction_memory_tb.sv" -log xvlog.log
xelab instruction_memory_tb -debug typical -s imem_tb_sim -log xelab.log
xsim imem_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/imem_wave.tcl" \
    -wdb imem_tb.wdb -onerror quit -onfinish stop -log xsim.log
if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {01..40}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 40 IMEM checks passed.' xsim.log
test -s imem_tb.wdb
test -s imem_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' "$run_dir/imem_tb.wdb" "$run_dir/imem_tb.wcfg"
