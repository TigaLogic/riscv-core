#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/mdu/logs"
mkdir -p "$arch_dir/build/mdu/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/mdu/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/rtl/core/mdu_op_pkg.sv" \
    "$arch_dir/rtl/core/mdu.sv" \
    "$arch_dir/verification/tb/mdu_tb.sv" -log xvlog.log
xelab mdu_tb -debug typical -s mdu_tb_sim -log xelab.log
xsim mdu_tb_sim -tclbatch "$arch_dir/scripts/mdu_wave.tcl" \
    -wdb mdu_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..6181}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 6181 MDU checks passed.' xsim.log
test -s mdu_tb.wdb
test -s mdu_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/mdu_tb.wdb" "$run_dir/mdu_tb.wcfg"
