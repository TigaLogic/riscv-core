#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/alu/logs"
mkdir -p "$arch_dir/build/alu/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/alu/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/../common/rtl/alu_op_pkg.sv" \
    "$arch_dir/../common/rtl/alu.sv" \
    "$arch_dir/verification/tb/alu_tb.sv" -log xvlog.log
xelab alu_tb -debug typical -s alu_tb_sim -log xelab.log
xsim alu_tb_sim -tclbatch "$arch_dir/scripts/alu_wave.tcl" \
    -wdb alu_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..1534}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 1534 ALU checks passed.' xsim.log
test -s alu_tb.wdb
test -s alu_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/alu_tb.wdb" "$run_dir/alu_tb.wcfg"
