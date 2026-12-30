#!/usr/bin/env bash
# Rerun the Lab 02 programs, then compare the pipeline with that trace.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/rv32i_regression"
cd "$(mktemp -d "$build_dir/rv32i_regression/run.XXXXXXXX")"
echo "Output: $PWD"
bash "$repo_dir/scripts/regression/multi_cycle/run_rv32i_regression.sh" iverilog > lab02.log 2>&1 ||
    { tail -20 lab02.log; exit 1; }
baseline="$(sed -n 's/^Output: //p' lab02.log)"
echo "Lab 02 baseline: $baseline"
checker="$repo_dir/software/tests/pipeline5/rv32i_pipeline_regression.py"
top=rv32i_pipeline_regression_tb
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/$top.sv")
for sim in iverilog xsim; do
    mkdir "$sim"
    cd "$sim"
    python3 "$checker" prepare "$baseline"
    if [[ "$sim" == iverilog ]]; then
        iverilog -g2012 -Wall -I "$repo_dir/verification/cores/pipeline5/assertions" -s "$top" -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
        vvp test.vvp 2>&1 | tee simulation.log
        logs=(compile.log simulation.log)
    else
        xvlog -sv -i "$repo_dir/verification/cores/pipeline5/assertions" "${sources[@]}" -log xvlog.log
        xelab "$top" -debug typical -s regression -log xelab.log
        # The memory images are too large to log. Keep the core and testbench.
        printf 'log_wave /%s/*\nlog_wave -r /%s/dut/*\nrun all\nquit\n' "$top" "$top" > run.tcl
        xsim regression -tclbatch run.tcl -onerror quit -log simulation.log
        logs=(xvlog.log xelab.log simulation.log)
        test -s regression.wdb
    fi
    if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then exit 1; fi
    grep -q '^Assertions:' simulation.log
    grep -q '^PASS: rv32i_pipeline_regression' simulation.log
    python3 "$checker" check "$baseline" > comparison.log || { tail -5 comparison.log; exit 1; }
    grep -v '^checked' comparison.log
    cd ..
done
cmp iverilog/trace.txt xsim/trace.txt && cmp iverilog/bus.txt xsim/bus.txt ||
    { echo "Simulators disagree"; exit 1; }
echo "PASS: identical traces in both simulators"
