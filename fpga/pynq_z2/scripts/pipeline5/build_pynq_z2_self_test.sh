#!/usr/bin/env bash
# Build the Lab 02 board self-test for this core. The last output line is its directory.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pynq_z2/pipeline5}"
programs="$(cd "$repo_dir/software/tests/multi_cycle" && pwd)"
mkdir -p "$build_dir/pynq_z2/program"
run_dir="$(mktemp -d "$build_dir/pynq_z2/program/run.XXXXXXXX")"
cd "$run_dir"
riscv64-unknown-elf-as -march=rv32im -mabi=ilp32 -o program.o "$programs/pynq_z2_self_test.S"
riscv64-unknown-elf-ld -m elf32lriscv -Ttext=0 --no-relax -e _start -o program.elf program.o
riscv64-unknown-elf-objcopy -O binary -j .text program.elf program.bin
riscv64-unknown-elf-objdump -d -M no-aliases program.elf > disassembly.txt
riscv64-unknown-elf-nm program.elf > symbols.txt
python3 -B "$programs/pynq_z2_self_test.py"
echo "$run_dir"
