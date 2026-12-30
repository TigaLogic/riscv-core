#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/writeback_stage"
cd "$(mktemp -d "$build_dir/writeback_stage/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/writeback_stage.f"
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/decode_stage.f"
sources+=("$repo_dir/rtl/cores/rv32/pipeline5/core/pipeline/pipeline_register.sv")
sources+=("$repo_dir/verification/cores/pipeline5/tb/writeback_stage_tb.sv")
iverilog -g2012 -Wall -s writeback_stage_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab writeback_stage_tb -debug typical -s writeback_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim writeback_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: writeback_stage retirement, RF and faults' "$log"
done
test -s writeback_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_writeback_stage.tcl"
test -s utilization.rpt
