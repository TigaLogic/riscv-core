#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/memory_stage"
cd "$(mktemp -d "$build_dir/memory_stage/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/memory_stage.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/memory_stage_tb.sv")
iverilog -g2012 -Wall -s memory_stage_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
iverilog -g2012 -Wall -DHIGH_WINDOW -s memory_stage_tb -o high.vvp "${sources[@]}" 2>&1 | tee high_compile.log
vvp high.vvp | tee high.log
xvlog -sv "${sources[@]}"
xelab memory_stage_tb -debug typical -s memory_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim memory_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log high_compile.log high.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log high.log xsim.log; do
    grep -E '^PASS: memory_stage transactions and byte lanes' "$log"
done
test -s memory_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_memory_stage.tcl"
test -s memory_stage.rpt
test -s data_memory_adapter.rpt
