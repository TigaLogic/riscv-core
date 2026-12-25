#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/register_file/logs"
mkdir -p "$arch_dir/build/register_file/xsim" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/register_file/xsim/run.XXXXXXXX")"
cd "$run_dir"
echo "XSim output: $run_dir"

xvlog -sv "$arch_dir/../common/rtl/register_file.sv" \
    "$arch_dir/verification/tb/register_file_tb.sv" -log xvlog.log
xelab register_file_tb -debug typical -s register_file_tb_sim -log xelab.log
xsim register_file_tb_sim -tclbatch "$arch_dir/scripts/rf_wave.tcl" \
    -wdb register_file_tb.wdb -onerror quit -onfinish stop -log xsim.log

if grep -Eiq '^[[:space:]]*(error|fatal):' xvlog.log xelab.log xsim.log; then
    exit 1
fi
for check in {0001..1114}; do
    grep -q "^PASS ${check}:" xsim.log
done
grep -Fxq 'PASS: all 1114 register file checks passed.' xsim.log
test -s register_file_tb.wdb
test -s register_file_tb.wcfg
for log in xvlog xelab xsim; do
    cp "$log.log" "$report_dir/$log.txt"
done
printf 'Open waveforms: xsim %q -gui -view %q\n' \
    "$run_dir/register_file_tb.wdb" "$run_dir/register_file_tb.wcfg"
