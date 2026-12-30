#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/hazard_detection"
cd "$(mktemp -d "$build_dir/hazard_detection/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/hazard_detection.f"
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/decode_stage.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/hazard_detection_tb.sv")
iverilog -g2012 -Wall -s hazard_detection_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab hazard_detection_tb -debug typical -s hazard_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim hazard_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: hazard_detection load-use' "$log"
done
test -s hazard_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_hazard_detection.tcl"
test -s utilization.rpt
