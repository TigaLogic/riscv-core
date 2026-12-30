#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/instruction_decoder/logs"
mkdir -p "$build_dir/instruction_decoder/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/instruction_decoder/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$repo_dir/rtl/common/packages/alu_op_pkg.sv" \
    "$repo_dir/rtl/common/packages/imm_sel_pkg.sv" \
    "$repo_dir/rtl/common/packages/decode_ctrl_pkg.sv" \
    "$repo_dir/rtl/common/decoder/instruction_decoder.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/instruction_decoder_tb.sv" -log xvlog.log
xelab instruction_decoder_tb -debug typical -s instruction_decoder_tb_sim -log xelab.log
xsim instruction_decoder_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/decoder_wave.tcl" \
    -wdb instruction_decoder_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..2318}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 2318 instruction decoder checks passed.' xsim.log
test -s instruction_decoder_tb.wdb
test -s instruction_decoder_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/instruction_decoder_tb.wdb" "$run_dir/instruction_decoder_tb.wcfg"
