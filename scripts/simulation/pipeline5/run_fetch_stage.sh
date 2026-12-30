#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/fetch_stage"
cd "$(mktemp -d "$build_dir/fetch_stage/run.XXXXXXXX")"
echo "Output: $PWD"
rtl="$repo_dir/rtl"
sources=("$rtl/cores/rv32/multi_cycle/core/control_pkg.sv" "$rtl/common/memory/synchronous_instruction_memory.sv"
         "$repo_dir/rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv" "$repo_dir/verification/cores/pipeline5/tb/fetch_stage_tb.sv")
iverilog -g2012 -Wall -s fetch_stage_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab fetch_stage_tb -debug typical -s fetch_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim fetch_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: fetch_stage 2048 cycles' "$log"
done
test -s fetch_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_fetch_stage.tcl"
test -s utilization.rpt
