#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/data_memory/logs"
mkdir -p "$build_dir/data_memory/iverilog" "$report_dir"
run_dir="$(mktemp -d "$build_dir/data_memory/iverilog/run.XXXXXXXX")"
cd "$run_dir"
echo "Icarus output: $run_dir"

iverilog -V > iverilog_version.log 2>&1
iverilog -g2012 -Wall -s data_memory_tb -o data_memory_tb.vvp \
    "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv" \
    "$repo_dir/verification/cores/single_cycle/tb/data_memory_tb.sv" 2>&1 | tee iverilog_compile.log
vvp data_memory_tb.vvp +dump 2>&1 | tee iverilog_sim.log

for check in {0001..2753}; do
    grep -q "^PASS ${check}:" iverilog_sim.log
done
grep -Fxq 'PASS: all 2753 data memory checks passed.' iverilog_sim.log
test -s data_memory_tb.vcd
for log in iverilog_version iverilog_compile iverilog_sim; do
    cp "$log.log" "$report_dir/$log.txt"
done

# Check static configuration guards at simulation time zero.
check_invalid_config() {
    local name="$1" message="$2"
    shift 2
    iverilog -g2012 -Wall -s data_memory "$@" \
        -o "$name.vvp" "$repo_dir/rtl/cores/rv32/single_cycle/memory/data_memory.sv"
    if vvp "$name.vvp" > "$name.log" 2>&1; then
        echo "FAIL: invalid configuration $name was accepted" >&2
        exit 1
    fi
    if ! grep -Fq "$message" "$name.log"; then
        cat "$name.log" >&2
        exit 1
    fi
    cp "$name.log" "$report_dir/$name.txt"
    echo "PASS: $name rejected"
}
check_invalid_config invalid_depth 'DMEM DEPTH_WORDS must be positive' \
    -P data_memory.DEPTH_WORDS=0
check_invalid_config invalid_negative_depth 'DMEM DEPTH_WORDS must be positive' \
    -P data_memory.DEPTH_WORDS=-1
check_invalid_config invalid_base 'DMEM BASE_ADDR must be 4-byte aligned' \
    -P data_memory.BASE_ADDR=1
check_invalid_config invalid_wrap 'DMEM range must not wrap past 32-bit address space' \
    -P data_memory.DEPTH_WORDS=2 -P data_memory.BASE_ADDR=4294967292
