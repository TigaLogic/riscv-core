#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
lab01="$arch_dir/../rv32im-single-cycle"
mode="${1:-xsim}"
case "$mode" in
    xsim|iverilog|synth) ;;
    *) echo "Usage: $0 [xsim|iverilog|synth]" >&2; exit 2 ;;
esac

mkdir -p "$arch_dir/build/reused_units/$mode"
run_dir="$(mktemp -d "$arch_dir/build/reused_units/$mode/run.XXXXXXXX")"
echo "Output: $run_dir"
sources=()
while IFS= read -r path || [[ -n "$path" ]]; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    sources+=("$arch_dir/$path")
done < "$arch_dir/scripts/rtl.f"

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
        vivado -mode batch -source "$lab01/scripts/synth_$script.tcl" \
            -log vivado.log -journal vivado.jou
        grep -Fq 'synth_design completed successfully' vivado.log
        for report in utilization timing_summary design_properties; do
            test -s "$report.rpt"
        done
        test -s "${unit}_synth.dcp"
        continue
    fi

    top="${unit}_tb"
    tb="$lab01/verification/tb/$top.sv"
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
