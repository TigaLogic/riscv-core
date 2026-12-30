#!/usr/bin/env bash
# Verify one step per cycle first. Two and four steps run only if it passes.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/divider_restoring"
cd "$(mktemp -d "$build_dir/divider_restoring/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/divider_restoring.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/divider_restoring_tb.sv")
for steps in 1 2 4; do
    mkdir "steps$steps"
    cd "steps$steps"
    iverilog -g2012 -Wall -Pdivider_restoring_tb.STEPS=$steps -s divider_restoring_tb \
        -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
    vvp test.vvp | tee iverilog.log
    xvlog -sv "${sources[@]}"
    xelab divider_restoring_tb -generic_top "STEPS=$steps" -debug typical -s divider_sim
    printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
    xsim divider_sim -tclbatch run.tcl -onerror quit
    if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
    for log in iverilog.log xsim.log; do
        grep -E "^PASS: divider_restoring STEPS=$steps " "$log"
    done
    test -s divider_sim.wdb
    cd ..
done
mkdir synth
cd synth
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_divider_restoring.tcl" -notrace
[[ "$(grep -c '^SYNTH: ' vivado.log)" == 6 ]]
if grep -E '^(ERROR|CRITICAL WARNING):' vivado.log; then exit 1; fi
