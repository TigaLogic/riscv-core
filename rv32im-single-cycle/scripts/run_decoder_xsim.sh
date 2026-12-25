#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/instruction_decoder/logs"
mkdir -p "$arch_dir/build/instruction_decoder/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/instruction_decoder/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/imm_sel_pkg.sv" \
    "$arch_dir/rtl/core/decode_ctrl_pkg.sv" \
    "$arch_dir/rtl/core/instruction_decoder.sv" \
    "$arch_dir/verification/tb/instruction_decoder_tb.sv" -log xvlog.log
xelab instruction_decoder_tb -debug typical -s instruction_decoder_tb_sim -log xelab.log
xsim instruction_decoder_tb_sim -tclbatch "$arch_dir/scripts/decoder_wave.tcl" \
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
