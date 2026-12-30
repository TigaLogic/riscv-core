#!/usr/bin/env bash
# Random RV32IM differential test. Usage: run_rv32im_random.sh [--first N] [--seeds N]
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/rv32im_random"
cd "$(mktemp -d "$build_dir/rv32im_random/run.XXXXXXXX")"
echo "Output: $PWD"
checker="$repo_dir/software/tests/pipeline5/rv32im_pipeline_random.py"
top=rv32i_pipeline_regression_tb
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/$top.sv")
for sim in iverilog xsim; do
    mkdir "$sim"
    cd "$sim"
    python3 -B "$checker" prepare "$@" > prepare.log 2>&1 || { tail -5 prepare.log; exit 1; }
    tail -1 prepare.log
    if [[ "$sim" == iverilog ]]; then
        iverilog -g2012 -Wall -I "$repo_dir/verification/cores/pipeline5/assertions" -P$top.ENABLE_M=1 -P$top.DATA_IMAGE=1 -s "$top" -o test.vvp \
            "${sources[@]}" 2>&1 | tee compile.log
        vvp test.vvp 2>&1 | tee simulation.log
        logs=(compile.log simulation.log)
    else
        xvlog -sv -i "$repo_dir/verification/cores/pipeline5/assertions" "${sources[@]}" -log xvlog.log
        xelab "$top" -generic_top "ENABLE_M=1" -generic_top "DATA_IMAGE=1" \
            -debug typical -s regression -log xelab.log
        # The run is long, so keep only the core's own signals.
        printf 'log_wave dut/*\nlog_wave dut/ex_control/*\nrun all\nquit\n' > run.tcl
        xsim regression -tclbatch run.tcl -onerror quit -log simulation.log
        logs=(xvlog.log xelab.log simulation.log)
        test -s regression.wdb
    fi
    if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then exit 1; fi
    grep -q '^MDU requests' simulation.log
    grep -q '^Assertions:' simulation.log
    grep -q '^Data RAM:' simulation.log
    grep -q '^PASS: rv32i_pipeline_regression' simulation.log
    python3 -B "$checker" check > comparison.log 2>&1 || { tail -5 comparison.log; exit 1; }
    grep -v '^checked' comparison.log
    cd ..
done
cmp iverilog/trace.txt xsim/trace.txt && cmp iverilog/bus.txt xsim/bus.txt &&
    cmp iverilog/memory.txt xsim/memory.txt ||
    { echo "Simulators disagree"; exit 1; }
echo "PASS: identical traces in both simulators"
