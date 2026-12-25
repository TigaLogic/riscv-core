#!/usr/bin/env bash
set -euo pipefail
arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sim="${1:-xsim}"
case "$sim" in
    xsim|iverilog) ;;
    *) echo "Usage: $0 [xsim|iverilog] [--first N] [--seeds N] [--suite riscv-tests]" >&2; exit 2 ;;
esac
if (( $# )); then shift; fi
programs="$arch_dir/verification/programs"
tb="$arch_dir/verification/tb/rv32im_regression_tb.sv"
checks="$arch_dir/verification/assertions"
mkdir -p "$arch_dir/build/rv32im_regression/$sim"
out="$(mktemp -d "$arch_dir/build/rv32im_regression/$sim/run.XXXXXXXX")"
echo "Output: $out"
# Resolve any relative suite directory before changing the working directory.
args=()
while (( $# )); do
    case "$1" in
        --suite) args+=(--suite "$(realpath -e "$2")"); shift 2 ;;
        --first|--seeds) args+=("$1" "$2"); shift 2 ;;
        *) echo "Unknown argument $1" >&2; exit 2 ;;
    esac
done
cd "$out"
reference="$programs/rv32im_regression.py"
python3 -B "$reference" prepare "${args[@]}" 2>&1 | tee prepare.log
sources=()
while IFS= read -r path || [[ -n "$path" ]]; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    sources+=("$arch_dir/$path")
done < "$arch_dir/scripts/rtl.f"

if [[ "$sim" == xsim ]]; then
    xvlog -sv -i "$checks" "${sources[@]}" "$tb" -log xvlog.log
    xelab rv32im_regression_tb -debug typical -s regression -log xelab.log
    printf 'run all\nquit\n' > run.tcl
    xsim regression -tclbatch run.tcl -onerror quit -log xsim.log
    logs=(xvlog.log xelab.log xsim.log)
else
    iverilog -g2012 -Wall -I "$checks" -s rv32im_regression_tb -o regression.vvp \
        "${sources[@]}" "$tb" 2>&1 | tee compile.log
    vvp regression.vvp 2>&1 | tee simulation.log
    logs=(compile.log simulation.log)
fi
if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then exit 1; fi
grep -Fxq 'PASS: RV32IM cycle monitor' "${logs[-1]}"
for state in 12 18; do
    grep -Fxq "CANCEL state=$state no late effects" "${logs[-1]}"
done
python3 -B "$reference" check 2>&1 | tee comparison.log
