#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/instruction_fetch/logs"
mkdir -p "$build_dir/instruction_fetch/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/instruction_fetch/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

mkdir -p verification/data
cp "$repo_dir/verification/cores/single_cycle/data/"{imem_test.hex,imem_small_test.hex} verification/data/
xvlog -sv "$repo_dir/rtl/common/frontend/program_counter.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/instruction_fetch.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/instruction_memory.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/instruction_fetch_tb.sv" -log xvlog.log
xelab instruction_fetch_tb -debug typical -s instruction_fetch_tb_sim -log xelab.log
xsim instruction_fetch_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/fetch_wave.tcl" \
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
