#!/usr/bin/env bash
# MDU integration with ENABLE_M=1 and two quotient bits per cycle.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/rv32im_mdu"
cd "$(mktemp -d "$build_dir/rv32im_mdu/run.XXXXXXXX")"
echo "Output: $PWD"
checker="$repo_dir/software/tests/pipeline5/rv32im_pipeline_mdu.py"
top=rv32i_pipeline_regression_tb
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/$top.sv")
for sim in iverilog xsim; do
    mkdir "$sim"
    cd "$sim"
    python3 "$checker" prepare
    if [[ "$sim" == iverilog ]]; then
        iverilog -g2012 -Wall -I "$repo_dir/verification/cores/pipeline5/assertions" -P$top.ENABLE_M=1 -s "$top" -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
        vvp test.vvp 2>&1 | tee simulation.log
        logs=(compile.log simulation.log)
    else
        xvlog -sv -i "$repo_dir/verification/cores/pipeline5/assertions" "${sources[@]}" -log xvlog.log
        xelab "$top" -generic_top "ENABLE_M=1" -debug typical -s regression -log xelab.log
        # -generic_top renames the root scope, so use paths relative to it.
        printf 'log_wave *\nlog_wave -r dut/*\nrun all\nquit\n' > run.tcl
        xsim regression -tclbatch run.tcl -onerror quit -log simulation.log
        logs=(xvlog.log xelab.log simulation.log)
        test -s regression.wdb
    fi
    if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then exit 1; fi
    grep -q '^MDU requests' simulation.log
    grep -q '^Assertions:' simulation.log
    grep -q '^PASS: rv32i_pipeline_regression' simulation.log
    python3 "$checker" check > comparison.log || { tail -5 comparison.log; exit 1; }
    grep -v '^checked' comparison.log
    cd ..
done
cmp iverilog/trace.txt xsim/trace.txt && cmp iverilog/bus.txt xsim/bus.txt ||
    { echo "Simulators disagree"; exit 1; }
echo "PASS: identical traces in both simulators"
