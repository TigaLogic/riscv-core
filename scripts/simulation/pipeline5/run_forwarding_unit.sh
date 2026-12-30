#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/forwarding_unit"
cd "$(mktemp -d "$build_dir/forwarding_unit/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/forwarding_unit.f"
sources+=("$repo_dir/rtl/cores/rv32/pipeline5/core/execute/execute_pkg.sv" "$repo_dir/rtl/cores/rv32/pipeline5/core/memory/memory_pkg.sv"
         "$repo_dir/verification/cores/pipeline5/tb/forwarding_unit_tb.sv")
iverilog -g2012 -Wall -s forwarding_unit_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab forwarding_unit_tb -debug typical -s forward_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim forward_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: forwarding_unit priority and hold' "$log"
done
test -s forward_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_forwarding_unit.tcl"
test -s utilization.rpt
