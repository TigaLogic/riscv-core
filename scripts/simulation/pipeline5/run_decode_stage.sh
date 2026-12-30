#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/decode_stage"
cd "$(mktemp -d "$build_dir/decode_stage/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/decode_stage.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/decode_stage_tb.sv")
for m in 0 1; do
    mkdir "enable_m$m"
    cd "enable_m$m"
    iverilog -g2012 -Wall -Pdecode_stage_tb.ENABLE_M=$m -s decode_stage_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
    vvp test.vvp | tee iverilog.log
    xvlog -sv "${sources[@]}"
    xelab decode_stage_tb -generic_top "ENABLE_M=$m" -debug typical -s decode_sim
    printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
    xsim decode_sim -tclbatch run.tcl -onerror quit
    if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
    for log in iverilog.log xsim.log; do
        grep -E "^PASS: decode_stage 131072 encodings.*ENABLE_M=$m" "$log"
    done
    test -s decode_sim.wdb
    cd ..
done
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_decode_stage.tcl"
test -s utilization.rpt
