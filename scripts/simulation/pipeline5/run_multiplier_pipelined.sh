#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/multiplier_pipelined"
cd "$(mktemp -d "$build_dir/multiplier_pipelined/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/multiplier_pipelined.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/multiplier_pipelined_tb.sv")
iverilog -g2012 -Wall -s multiplier_pipelined_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab multiplier_pipelined_tb -debug typical -s multiplier_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim multiplier_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: multiplier_pipelined' "$log"
done
test -s multiplier_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_multiplier_pipelined.tcl"
test -s utilization.rpt
