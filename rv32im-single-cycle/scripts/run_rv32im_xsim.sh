#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/rv32im_core/logs"
mkdir -p "$arch_dir/build/rv32im_core/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/rv32im_core/xsim/run.XXXXXXXX")"
cd "$run_dir"
mkdir -p verification/programs
cp "$arch_dir/verification/programs/rv32im_core_test.hex" "$arch_dir/verification/programs/rv32im_core_expected.txt" verification/programs/
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/rtl/core/mdu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/core_status_pkg.sv" \
    "$arch_dir/rtl/core/program_counter.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/rtl/core/rv32im_instruction_decoder.sv" \
    "$arch_dir/../common/rtl/register_file.sv" \
    "$arch_dir/../common/rtl/immediate_generator.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/rtl/core/mdu.sv" \
    "$arch_dir/rtl/core/branch_unit.sv" \
    "$arch_dir/rtl/core/next_pc_logic.sv" \
    "$arch_dir/rtl/core/load_store_unit.sv" \
    "$arch_dir/rtl/core/rv32im_core.sv" \
    "$arch_dir/rtl/memory/instruction_memory.sv" \
    "$arch_dir/rtl/memory/data_memory.sv" \
    "$arch_dir/rtl/top/rv32im_system_top.sv" \
    "$arch_dir/verification/tb/rv32im_system_top_tb.sv" -log xvlog.log
xelab rv32im_system_top_tb -debug typical -s rv32im_system_top_tb_sim -log xelab.log
xsim rv32im_system_top_tb_sim -tclbatch "$arch_dir/scripts/rv32im_core_wave.tcl" \
    -wdb rv32im_system_top_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..0271}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 271 RV32IM system checks passed.' xsim.log
test -s rv32im_system_top_tb.wdb
test -s rv32im_system_top_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/rv32im_system_top_tb.wdb" "$run_dir/rv32im_system_top_tb.wcfg"
