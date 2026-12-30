#!/usr/bin/env bash
# Usage: run_pynq_z2_tb.sh iverilog
#        run_pynq_z2_tb.sh xsim <implementation run directory> [CPU period in ns]
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pynq_z2/pipeline5}"
sim="${1:-iverilog}"
case "$sim" in
    iverilog) ;;
    xsim)
        impl="$(realpath -e "${2:?Give the implementation run directory with the generated clock IP}")"
        ip="$(dirname "$(find "$impl/project" -name pynq_z2_pipeline_clk_wiz_clk_wiz.v | head -1)")"
        period="${3:-20}" ;;
    *) echo "Usage: $0 [iverilog | xsim <implementation run> [period_ns]]" >&2; exit 2 ;;
esac
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv" "$repo_dir/verification/cores/pipeline5/tb/pynq_z2_pipeline_top_tb.sv")
images="$(bash "$repo_dir/fpga/pynq_z2/scripts/pipeline5/build_pynq_z2_self_test.sh" | tail -1)"
mkdir -p "$build_dir/pynq_z2/$sim"
run_dir="$(mktemp -d "$build_dir/pynq_z2/$sim/run.XXXXXXXX")"
cd "$run_dir"
echo "Output: $run_dir"
cp "$images"/{pynq_z2_self_test.hex,expected.hex,summary.txt} .
if [[ "$sim" == iverilog ]]; then
    iverilog -g2012 -Wall -s pynq_z2_pipeline_top_tb -o board.vvp \
        "$repo_dir/verification/cores/pipeline5/tb/pynq_z2_pipeline_clk_wiz_model.sv" "${sources[@]}" 2>&1 | tee compile.log
    vvp board.vvp 2>&1 | tee simulation.log
    logs=(compile.log simulation.log)
else
    vivado_root="$(dirname "$(dirname "$(realpath "$(command -v vivado)")")")"
    xvlog "$ip"/pynq_z2_pipeline_clk_wiz{,_clk_wiz}.v "$vivado_root/data/verilog/src/glbl.v" -log ip.log
    xvlog -sv "${sources[@]}" -log xvlog.log
    xelab work.pynq_z2_pipeline_top_tb work.glbl -L unisims_ver -debug typical -s board -log xelab.log
    printf 'log_wave /pynq_z2_pipeline_top_tb/*\nlog_wave /pynq_z2_pipeline_top_tb/dut/*\nrun all\nquit\n' > run.tcl
    xsim board -tclbatch run.tcl -wdb board.wdb -testplusarg "period=$period" -onerror quit -log simulation.log
    test -s board.wdb
    logs=(xvlog.log xelab.log simulation.log)
fi
if grep -Ei '^[[:space:]]*(error|fatal|warning):|: warning:' "${logs[@]}"; then exit 1; fi
grep -q '^PASS: pynq_z2_pipeline_top ' simulation.log
