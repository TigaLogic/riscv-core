#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/multi_cycle}"
unit="${1:-}"
sim="${2:-xsim}"
case "$sim" in
    xsim|iverilog) ;;
    *) echo "Usage: $0 <unit> [xsim|iverilog]" >&2; exit 2 ;;
esac
case "$unit" in
    rv32im_multicycle_system) marker="PASS: RV32I System 23 commits, 129 cycles, 8 loads, 3 stores, EBREAK" ;;
    rv32im_multicycle_core) marker="PASS: RV32I Core side-effect guards" ;;
    rv32im_multicycle_core_window) marker="PASS: DMEM window matches the 33-bit reference in 5 configurations" ;;
    multicycle_mdu) marker="PASS: multicycle_mdu dispatch, timing, result hold and reset" ;;
    rv32im_integration) marker="PASS: RV32IM System 21 commits, 306 cycles, 16 M instructions, EBREAK" ;;
    divider_iterative) marker="PASS: divider_iterative 4 operations, 400 directed, 4096 random, 4 reset cancellations" ;;
    multiplier_dsp) marker="PASS: multiplier_dsp 4 operations, 400 directed, 4096 random, 4 reset cancellations" ;;
    control_unit) marker="PASS: control_unit state and side-effect checks" ;;
    datapath) marker="PASS: datapath control and capture checks" ;;
    control_pkg) marker="PASS: control_pkg contract checks" ;;
    multicycle_decoder) marker="PASS: 135172 decoder vectors, both M configurations" ;;
    multicycle_lsu) marker="PASS: 898 LSU checks" ;;
    synchronous_instruction_memory) marker="PASS: 10 synchronous IMEM cycles" ;;
    synchronous_data_memory) marker="PASS: 64 synchronous DMEM cycles" ;;
    *) echo "Unknown unit: $unit" >&2; exit 2 ;;
esac

list_file="${unit}_tb.f"
sources=()
for list in rtl.f "$list_file"; do
    while IFS= read -r path || [[ -n "$path" ]]; do
        [[ -z "$path" || "$path" == \#* ]] && continue
        sources+=("$repo_dir/$path")
    done < "$repo_dir/configs/multi_cycle/$list"
done

mkdir -p "$build_dir/$unit/$sim"
run_dir="$(mktemp -d "$build_dir/$unit/$sim/run.XXXXXXXX")"
cd "$run_dir"
echo "Output: $run_dir"
case "$unit" in
    rv32im_multicycle_system|rv32im_integration)
        isa=rv32i
        if [[ "$unit" == rv32im_integration ]]; then isa=rv32im; fi
        image_dir="$(bash "$repo_dir/software/tools/multi_cycle/build_step07_smoke.sh" "$isa")"
        echo "Image: $image_dir"
        cp "$image_dir"/smoke_{imem,dmem}.hex .
        ;;
    datapath|synchronous_instruction_memory|synchronous_data_memory)
        cp "$repo_dir"/verification/cores/multi_cycle/data/memory_{edges,small}.hex .
        ;;
esac
if [[ "$sim" == xsim ]]; then
    xvlog -sv "${sources[@]}" -log xvlog.log
    xelab ${unit}_tb -debug typical -s ${unit}_sim -log xelab.log
    printf 'run all\nquit\n' > run.tcl
    xsim ${unit}_sim -tclbatch run.tcl -onerror quit -log xsim.log
    logs=(xvlog.log xelab.log xsim.log)
else
    iverilog -g2012 -Wall -s ${unit}_tb -o ${unit}.vvp "${sources[@]}" 2>&1 | tee compile.log
    vvp ${unit}.vvp 2>&1 | tee simulation.log
    logs=(compile.log simulation.log)
fi
if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then
    exit 1
fi
grep -Fxq "$marker" "${logs[-1]}"
