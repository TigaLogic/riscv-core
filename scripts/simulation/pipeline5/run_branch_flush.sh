#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/branch_flush"
cd "$(mktemp -d "$build_dir/branch_flush/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
declare -A seen=()
for unit in branch_flush pipeline_control decode_stage execute_stage memory_stage writeback_stage; do
    while IFS= read -r path; do
        if [[ ! -v "seen[$path]" ]]; then
            sources+=("$repo_dir/$path")
            seen[$path]=1
        fi
    done < "$repo_dir/configs/pipeline5/$unit.f"
done
sources+=("$repo_dir/rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv")
sources+=("$repo_dir/verification/cores/pipeline5/tb/branch_flush_tb.sv")
iverilog -g2012 -Wall -s branch_flush_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab branch_flush_tb -debug typical -s branch_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim branch_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: branch_flush' "$log"
done
test -s branch_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_branch_flush.tcl"
test -s utilization.rpt
