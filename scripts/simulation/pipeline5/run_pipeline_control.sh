#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/pipeline_control"
cd "$(mktemp -d "$build_dir/pipeline_control/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
declare -A seen=()
for unit in pipeline_control decode_stage execute_stage memory_stage writeback_stage; do
    while IFS= read -r path; do
        if [[ ! -v "seen[$path]" ]]; then
            sources+=("$repo_dir/$path")
            seen[$path]=1
        fi
    done < "$repo_dir/configs/pipeline5/$unit.f"
done
sources+=("$repo_dir/verification/cores/pipeline5/tb/pipeline_control_tb.sv")
iverilog -g2012 -Wall -s pipeline_control_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab pipeline_control_tb -debug typical -s control_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim control_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: pipeline_control stop and drain' "$log"
done
test -s control_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_pipeline_control.tcl"
test -s utilization.rpt
