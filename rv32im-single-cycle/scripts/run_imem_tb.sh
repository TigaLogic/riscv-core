#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

report_dir="docs/experiments/instruction_memory/logs"
mkdir -p build "$report_dir"
iverilog -V > build/iverilog_version.log 2>&1
iverilog -g2012 -Wall -s instruction_memory_tb \
    -o build/imem_tb.vvp \
    rtl/memory/instruction_memory.sv \
    verification/tb/instruction_memory_tb.sv 2>&1 | tee build/iverilog_compile.log
vvp build/imem_tb.vvp +dump 2>&1 | tee build/iverilog_sim.log

# Require every check and a completed testbench, as well as waveform data.
for check in {01..40}; do
    grep -q "^PASS ${check}:" build/iverilog_sim.log
done
grep -Fxq 'PASS: all 40 IMEM checks passed.' build/iverilog_sim.log
test -s build/imem_tb.vcd
cp build/iverilog_sim.log "$report_dir/iverilog_sim.txt"
cp build/iverilog_compile.log "$report_dir/iverilog_compile.txt"
cp build/iverilog_version.log "$report_dir/iverilog_version.txt"

# Invalid static configurations must fail at simulation time zero.
check_invalid_config() {
    local name="$1" message="$2"
    shift 2
    iverilog -g2012 -Wall -s instruction_memory "$@" \
        -o "build/${name}.vvp" rtl/memory/instruction_memory.sv
    if vvp "build/${name}.vvp" > "build/${name}.log" 2>&1; then
        echo "FAIL: invalid configuration $name was accepted" >&2
        exit 1
    fi
    if ! grep -Fq "$message" "build/${name}.log"; then
        cat "build/${name}.log" >&2
        exit 1
    fi
    cp "build/${name}.log" "$report_dir/${name}.txt"
    echo "PASS: $name rejected"
}

check_invalid_config invalid_depth 'IMEM DEPTH_WORDS must be positive' \
    -P instruction_memory.DEPTH_WORDS=0
check_invalid_config invalid_base 'IMEM BASE_ADDR must be 4-byte aligned' \
    -P instruction_memory.BASE_ADDR=1
check_invalid_config invalid_wrap 'IMEM range must not wrap past 32-bit address space' \
    -P instruction_memory.DEPTH_WORDS=2 -P instruction_memory.BASE_ADDR=4294967292
