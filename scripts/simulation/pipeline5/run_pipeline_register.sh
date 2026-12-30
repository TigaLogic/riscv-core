#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/pipeline_register"
cd "$(mktemp -d "$build_dir/pipeline_register/run.XXXXXXXX")"
echo "Output: $PWD"
rtl="$repo_dir/rtl/cores/rv32/pipeline5/core/pipeline/pipeline_register.sv"
tb="$repo_dir/verification/cores/pipeline5/tb/pipeline_register_tb.sv"
iverilog -g2012 -s pipeline_register_tb -o test.vvp "$rtl" "$tb"
vvp test.vvp | tee iverilog.log
xvlog -sv "$rtl" "$tb"
xelab pipeline_register_tb -debug typical -s slot_sim
printf "log_wave -r /*\nrun all\nquit\n" > run.tcl
xsim slot_sim -tclbatch run.tcl -onerror quit
for log in iverilog.log xsim.log; do
    grep -Fx 'PASS: pipeline_register 1024 cycles' "$log"
    if grep -Ei 'fatal:|error:|warning:' "$log"; then exit 1; fi
done
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_pipeline_register.tcl"
