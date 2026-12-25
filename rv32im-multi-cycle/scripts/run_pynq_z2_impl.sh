#!/usr/bin/env bash
# Usage: run_pynq_z2_impl.sh [CPU MHz]. Builds a bitstream and does not program a board.
set -euo pipefail
arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mhz="${1:-50}"
if (( $# > 1 )) || [[ ! "$mhz" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    echo "Usage: $0 [CPU MHz]" >&2
    exit 2
fi
images="$(bash "$arch_dir/scripts/build_pynq_z2_self_test.sh" | tail -1)"
mkdir -p "$arch_dir/build/pynq_z2/implementation"
run_dir="$(mktemp -d "$arch_dir/build/pynq_z2/implementation/run.${mhz}MHz.XXXXXXXX")"
cd "$run_dir"
echo "Output: $run_dir"
cp "$images"/{pynq_z2_self_test.hex,summary.txt,disassembly.txt} .
rc=0
vivado -mode batch -source "$arch_dir/scripts/implement_pynq_z2.tcl" \
    -tclargs "$mhz" "$run_dir/pynq_z2_self_test.hex" > console.log 2>&1 || rc=$?
[[ ! -f implementation_result.txt ]] || cat implementation_result.txt
if (( rc )); then tail -20 console.log; exit "$rc"; fi
grep -q '^BITSTREAM: ' console.log
test -s pynq_z2_multicycle_top.bit
sha256sum pynq_z2_multicycle_top.bit | tee bitstream.sha256

# The routed netlist contains the ROM image that the bitstream loads.
mkdir netlist && cd netlist
vivado_root="$(dirname "$(dirname "$(realpath "$(command -v vivado)")")")"
xvlog ../routed_funcsim.v "$vivado_root/data/verilog/src/glbl.v" > xvlog.log
xvlog -sv "$arch_dir/verification/tb/pynq_z2_multicycle_netlist_tb.sv" >> xvlog.log
xelab work.pynq_z2_multicycle_netlist_tb work.glbl -L unisims_ver -L secureip -s netlist > xelab.log
xsim netlist -R > simulation.log
grep -E '^(CHECK|PASS|Fatal|FATAL)' simulation.log
grep -Fxq 'PASS: routed netlist board self-test' simulation.log
