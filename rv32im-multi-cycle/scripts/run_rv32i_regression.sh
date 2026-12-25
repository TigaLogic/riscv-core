#!/usr/bin/env bash
set -euo pipefail
arch="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sim=${1:-xsim}
case "$sim" in
    xsim|iverilog) ;;
    *) echo "Usage: $0 [xsim|iverilog]" >&2; exit 2 ;;
esac
mkdir -p "$arch/build/rv32i_regression/$sim"
cd "$(mktemp -d "$arch/build/rv32i_regression/$sim/run.XXXXXXXX")"
echo "Output: $PWD"
reference="$arch/verification/programs/rv32i_regression.py"
python3 "$reference" prepare
sources=()
while IFS= read -r path; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    sources+=("$arch/$path")
done < "$arch/scripts/rtl.f"
sources+=("$arch/verification/tb/rv32i_regression_tb.sv")
if [[ "$sim" == xsim ]]; then
    xvlog -sv "${sources[@]}" -log xvlog.log
    xelab rv32i_regression_tb -debug typical -s regression -log xelab.log
    printf 'run all\nquit\n' > run.tcl
    xsim regression -tclbatch run.tcl -onerror quit -log xsim.log
    logs=(xvlog.log xelab.log xsim.log)
else
    iverilog -g2012 -Wall -s rv32i_regression_tb -o regression.vvp "${sources[@]}" 2>&1 | tee compile.log
    vvp regression.vvp 2>&1 | tee simulation.log
    logs=(compile.log simulation.log)
fi
if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then exit 1; fi
grep -Fxq "PASS: RV32I retirement monitor" "${logs[-1]}"
python3 "$reference" check | tee comparison.log
