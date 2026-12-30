#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/multi_cycle}"
case "${1:-all}" in
    core) tops=(rv32im_multicycle_core) ;;
    system) tops=(rv32im_multicycle_system) ;;
    all) tops=(rv32im_multicycle_core rv32im_multicycle_system) ;;
    *) echo "Expected core, system or all" >&2; exit 2 ;;
esac
case "${2:-both}" in
    50|100) clocks=("$2") ;;
    both) clocks=(50 100) ;;
    *) echo "Expected 50, 100 or both" >&2; exit 2 ;;
esac

mkdir -p "$build_dir/step14_route"
work="$(mktemp -d "$build_dir/step14_route/run.XXXXXXXX")"
echo "Output: $work"
images="$(bash "$repo_dir/software/tools/multi_cycle/build_step07_smoke.sh" rv32im)"
cp "$images"/smoke_{imem,dmem}.hex "$work/"
echo "Image: $images"
for top in "${tops[@]}"; do
    for mhz in "${clocks[@]}"; do
        out="$work/${top}_${mhz}MHz"
        mkdir "$out"
        cd "$out"
        if [[ "$top" == rv32im_multicycle_system ]]; then
            cp "$work"/smoke_{imem,dmem}.hex .
        fi
        echo "Running $top at $mhz MHz"
        vivado -mode batch -source "$repo_dir/scripts/synthesis/multi_cycle/route_rv32im.tcl" \
            -tclargs "$top" "$mhz" > console.log 2>&1 || { tail -30 console.log; exit 1; }
        grep -Fxq "ROUTED: $top $mhz MHz" vivado.log
        test -s routed.dcp
        for kind in route clocks checks timing setup hold internal utilization hierarchy fanout drc; do
            test -s "$kind.rpt"
        done
        echo "Reports: $out"
    done
done

# Check the internal domain separately from the OOC boundary ports.
# A completed implementation can still have negative timing slack.
cd "$work"
checkpoints=("$work"/*/routed.dcp)
vivado -mode batch -source "$repo_dir/scripts/synthesis/multi_cycle/check_route_paths.tcl" \
    -tclargs "${checkpoints[@]}" > audit.log 2>&1 || { tail -30 audit.log; exit 1; }
for checkpoint in "${checkpoints[@]}"; do
    grep -Fxq "CHECKED: $checkpoint" audit.log
    out="${checkpoint%/*}"
    test -s "$out/internal_hold.rpt"
    test -s "$out/endpoints.tsv"
    echo "${out##*/}"
    cat "$out/endpoints.tsv"
    if grep -Fq 'All user specified timing constraints are met.' "$out/timing.rpt"; then
        echo "Timing: MET"
    elif grep -Fq 'Timing constraints are not met.' "$out/timing.rpt"; then
        echo "Timing: NOT MET"
    else
        echo "Unexpected timing summary in $out" >&2
        exit 1
    fi
done
