#!/usr/bin/env bash
# Mixed RV32IM dependences. Usage: run_rv32im_hazards.sh [--suite riscv-tests]
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
suite=()
if (( $# )); then
    [[ $# == 2 && "$1" == --suite ]] || { echo "Usage: $0 [--suite riscv-tests]" >&2; exit 2; }
    suite=("$(realpath -e "$2")")
fi
mkdir -p "$build_dir/rv32im_hazards"
cd "$(mktemp -d "$build_dir/rv32im_hazards/run.XXXXXXXX")"
echo "Output: $PWD"
checker="$repo_dir/software/tests/pipeline5/rv32im_pipeline_hazards.py"
top=rv32i_pipeline_regression_tb
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/$top.sv")
for sim in iverilog xsim; do
    mkdir "$sim"
    cd "$sim"
    python3 -B "$checker" prepare "${suite[@]}" > prepare.log 2>&1 || { tail -5 prepare.log; exit 1; }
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
    grep -q '^PASS: rv32i_pipeline_regression' simulation.log
    python3 -B "$checker" check > comparison.log 2>&1 || { tail -5 comparison.log; exit 1; }
    grep -v '^checked' comparison.log
    cd ..
done
cmp iverilog/trace.txt xsim/trace.txt && cmp iverilog/bus.txt xsim/bus.txt ||
    { echo "Simulators disagree"; exit 1; }
echo "PASS: identical traces in both simulators"
