#!/usr/bin/env bash
# Standalone production-list probes, independent of the testbench tops.
set -euo pipefail
ulimit -c 0
repo="$(cd "$(dirname "$0")/../.." && pwd)"
core=$1
tool=$2
out=$3
mkdir -p "$out"
cd "$out"
root=$repo
list="$repo/configs/$core/rtl.f"
case "$core" in
    single_cycle) top=rv32im_system_top ;;
    multi_cycle) top=rv32im_multicycle_system ;;
    pipeline5)
        top=rv32im_pipeline_system
        if [[ ! -f "$list" ]]; then
            root=$repo/rv32im-pipeline
            list=$root/scripts/rtl.f
        fi ;;
    *) exit 2 ;;
esac
sources=()
while IFS= read -r item; do sources+=("$root/$item"); done < "$list"
case "$tool" in
    iverilog) iverilog -g2012 -Wall -s "$top" -tnull "${sources[@]}" ;;
    xsim)
        xvlog -sv "${sources[@]}"
        xelab "$top" -s system ;;
    *) exit 2 ;;
esac
