#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
core=$1
steps=$2
out=$3
tb="$PWD/verification/benchmarks/coremark"
# Retain all diagnostics. Only the pre-existing production RTL width,
# unsigned lower-bound and settle-loop diagnostics are expected.
verilator -Wno-fatal --cc --exe -O3 --top-module coremark_tb -D"${core^^}" -GDIV_STEPS="$steps" \
    -f "configs/$core/rtl.f" "$tb/coremark_tb.sv" "$tb/main.cpp" --Mdir "$out" 2> "$out.lint" || { cat "$out.lint"; exit 1; }
cat "$out.lint"
if grep '^%Warning' "$out.lint" | grep -Ev '^%Warning-(WIDTHEXPAND|WIDTHTRUNC|UNSIGNED|UNOPTFLAT): rtl/'; then
    exit 1
fi
make -C "$out" -f Vcoremark_tb.mk -j3 CXX=g++ LINK=g++ AR=ar PERL=perl \
    PYTHON3=python3 OPT_FAST=-O3 Vcoremark_tb
