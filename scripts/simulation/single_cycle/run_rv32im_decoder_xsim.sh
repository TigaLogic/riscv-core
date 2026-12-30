#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32im_core/logs/decoder"
mkdir -p "$build_dir/rv32im_core/decoder/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32im_core/decoder/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/common/packages/mdu_op_pkg.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/rtl/common/decoder/rv32im_instruction_decoder.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/rv32im_instruction_decoder_tb.sv" -log xvlog.log
xelab rv32im_instruction_decoder_tb -debug typical -s rv32im_instruction_decoder_tb_sim -log xelab.log
xsim rv32im_instruction_decoder_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/rv32im_decoder_wave.tcl" \
    -wdb rv32im_instruction_decoder_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..2329}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 2329 RV32IM instruction decoder checks passed.' xsim.log
test -s rv32im_instruction_decoder_tb.wdb
test -s rv32im_instruction_decoder_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/rv32im_instruction_decoder_tb.wdb" "$run_dir/rv32im_instruction_decoder_tb.wcfg"
