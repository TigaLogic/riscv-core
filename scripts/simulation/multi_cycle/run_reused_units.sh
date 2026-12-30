#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/multi_cycle}"
mode="${1:-xsim}"
case "$mode" in
    xsim|iverilog|synth) ;;
    *) echo "Usage: $0 [xsim|iverilog|synth]" >&2; exit 2 ;;
esac

mkdir -p "$build_dir/reused_units/$mode"
run_dir="$(mktemp -d "$build_dir/reused_units/$mode/run.XXXXXXXX")"
echo "Output: $run_dir"
sources=()
while IFS= read -r path || [[ -n "$path" ]]; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/multi_cycle/rtl.f"

for unit in register_file alu immediate_generator; do
    case "$unit" in
        register_file)       count=1114; label="register file";       script=rf ;;
        alu)                 count=1534; label=ALU;                   script=alu ;;
        immediate_generator) count=205;  label="immediate generator"; script=immgen ;;
    esac
    mkdir "$run_dir/$unit"
    cd "$run_dir/$unit"
    if [[ "$mode" == synth ]]; then
        # The Lab 01 Tcl scripts write only relative to the working directory.
        vivado -mode batch -source "$repo_dir/scripts/synthesis/single_cycle/synth_$script.tcl" \
            -log vivado.log -journal vivado.jou
        grep -Fq 'synth_design completed successfully' vivado.log
        for report in utilization timing_summary design_properties; do
            test -s "$report.rpt"
        done
        test -s "${unit}_synth.dcp"
        continue
    fi

    top="${unit}_tb"
    tb="$repo_dir/verification/cores/single_cycle/tb/$top.sv"
    if [[ "$mode" == xsim ]]; then
        xvlog -sv "${sources[@]}" "$tb" -log xvlog.log
        xelab "$top" -debug typical -s snapshot -log xelab.log
        printf 'run all\nquit\n' > run.tcl
        xsim snapshot -tclbatch run.tcl -onerror quit -log xsim.log
        logs=(xvlog.log xelab.log xsim.log)
    else
        iverilog -g2012 -Wall -s "$top" -o test.vvp "${sources[@]}" "$tb" 2>&1 | tee compile.log
        vvp test.vvp 2>&1 | tee simulation.log
        logs=(compile.log simulation.log)
    fi
    if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then
        exit 1
    fi
    awk -v expected="$count" '
        /^PASS [0-9]+:/ { if ($2 + 0 != ++seen) exit 1 }
        END { if (seen != expected) exit 1 }
    ' "${logs[-1]}"
    grep -Fxq "PASS: all $count $label checks passed." "${logs[-1]}"
done
echo "PASS: $mode register_file, alu, immediate_generator"
