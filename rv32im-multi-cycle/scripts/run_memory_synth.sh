#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$arch_dir/build/memory/synth"
run_dir="$(mktemp -d "$arch_dir/build/memory/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Output: $run_dir"
vivado -mode batch -source "$arch_dir/scripts/synth_memories.tcl"
for kind in instruction data; do
    top="synchronous_${kind}_memory"
    grep -Eq "^PASS: $top [1-9][0-9]* BRAM primitives$" vivado.log
    for file in "${top}.dcp" "${top}_funcsim.v" "${top}_"{utilization,timing,primitive}.rpt; do
        test -s "$file"
    done
done

# Both functional exports include glbl. Compile its definition only once.
xvlog synchronous_instruction_memory_funcsim.v -log rom.log
xvlog -d GLBL synchronous_data_memory_funcsim.v -log ram.log
xvlog -sv "$arch_dir/verification/tb/memory_netlist_tb.sv" -log tb.log
xelab work.memory_netlist_tb work.glbl -L unisims_ver -s memory_sim -log xelab.log
printf 'run all\nquit\n' > run.tcl
xsim memory_sim -tclbatch run.tcl -onerror quit -log xsim.log
if grep -Ei '^(ERROR|FATAL|CRITICAL WARNING):' vivado.log rom.log ram.log tb.log xelab.log xsim.log; then
    exit 1
fi
grep -Fxq 'PASS: memory netlists, 8192 ROM words, 8192 RAM words, 16 masks, disabled hold' xsim.log
