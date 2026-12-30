#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32im_core/logs"
mkdir -p "$build_dir/rv32im_core/xsim" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32im_core/xsim/run.XXXXXXXX")"
cd "$run_dir"
mkdir -p verification/programs
cp "$repo_dir/software/tests/single_cycle/rv32im_core_test.hex" "$repo_dir/software/tests/single_cycle/rv32im_core_expected.txt" verification/programs/
echo "XSim output: $run_dir"

sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/single_cycle/rtl.f"
xvlog -sv \
    "${sources[@]}" \
    "$repo_dir/verification/cores/single_cycle/tb/rv32im_system_top_tb.sv" -log xvlog.log
xelab rv32im_system_top_tb -debug typical -s rv32im_system_top_tb_sim -log xelab.log
xsim rv32im_system_top_tb_sim -tclbatch "$repo_dir/scripts/simulation/single_cycle/rv32im_core_wave.tcl" \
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
