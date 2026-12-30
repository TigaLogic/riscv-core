#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/execution_control"
cd "$(mktemp -d "$build_dir/execution_control/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/execution_control.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/execution_control_tb.sv")
iverilog -g2012 -Wall -s execution_control_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab execution_control_tb -debug typical -s unit_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim unit_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: execution_control' "$log"
done
test -s unit_sim.wdb
