#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/instruction_memory_adapter"
cd "$(mktemp -d "$build_dir/instruction_memory_adapter/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/instruction_memory_adapter.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/instruction_memory_adapter_tb.sv")
iverilog -g2012 -Wall -s instruction_memory_adapter_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab instruction_memory_adapter_tb -debug typical -s adapter_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim adapter_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: instruction_memory_adapter' "$log"
done
test -s adapter_sim.wdb
