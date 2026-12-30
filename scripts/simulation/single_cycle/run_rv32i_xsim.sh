#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32i_core/logs"
mkdir -p "$build_dir/rv32i_core/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32i_core/xsim/run.XXXXXXXX")"
cd "$run_dir"
mkdir -p verification/programs
cp "$repo_dir/software/tests/single_cycle/rv32i_core_test.hex" "$repo_dir/software/tests/single_cycle/rv32i_core_expected.txt" verification/programs/
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/core_status_pkg.sv" \
    "$repo_dir/rtl/common/frontend/program_counter.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/register_file/register_file.sv" \
    "$repo_dir/rtl/common/immediate/immediate_generator.sv" \
    "$repo_dir/rtl/common/alu/alu.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/branch_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/next_pc_logic.sv" \
    "$repo_dir/rtl/common/lsu/load_store_unit.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/core/rv32i_core.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/instruction_memory.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv" \
    "$repo_dir/rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/rv32i_system_top_tb.sv" -log xvlog.log
xelab rv32i_system_top_tb -debug typical -s rv32i_system_top_tb_sim -log xelab.log
xsim rv32i_system_top_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/rv32i_core_wave.tcl" \
    -wdb rv32i_system_top_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..0232}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 232 RV32I system checks passed.' xsim.log
test -s rv32i_system_top_tb.wdb
test -s rv32i_system_top_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/rv32i_system_top_tb.wdb" "$run_dir/rv32i_system_top_tb.wcfg"
