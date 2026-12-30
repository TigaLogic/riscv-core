#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/execute_stage"
cd "$(mktemp -d "$build_dir/execute_stage/run.XXXXXXXX")"
echo "Output: $PWD"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/execute_stage.f"
for path in rtl/common/packages/imm_sel_pkg.sv rtl/common/immediate/immediate_generator.sv rtl/common/register_file/register_file.sv \
            rtl/common/packages/mdu_op_pkg.sv \
            rtl/common/decoder/instruction_decoder.sv rtl/common/decoder/rv32im_instruction_decoder.sv \
            rtl/cores/rv32/pipeline5/core/decode/decode_stage.sv; do
    sources+=("$repo_dir/$path")
done
sources+=("$repo_dir/verification/cores/pipeline5/tb/execute_stage_tb.sv")
iverilog -g2012 -Wall -s execute_stage_tb -o test.vvp "${sources[@]}" 2>&1 | tee compile.log
vvp test.vvp | tee iverilog.log
xvlog -sv "${sources[@]}"
xelab execute_stage_tb -debug typical -s execute_sim
printf 'log_wave -r /*\nrun all\nquit\n' > run.tcl
xsim execute_sim -tclbatch run.tcl -onerror quit
if grep -Ei '^(fatal|error|warning):|: warning:' compile.log iverilog.log xvlog.log xelab.log xsim.log; then exit 1; fi
for log in iverilog.log xsim.log; do
    grep -E '^PASS: execute_stage ALU, control flow and alignment' "$log"
done
test -s execute_sim.wdb
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_execute_stage.tcl"
test -s utilization.rpt
