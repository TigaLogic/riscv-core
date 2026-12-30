#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
port=$PWD/software/benchmarks/coremark
out=$(realpath -e "$1")
shift
prefix=${CROSS_COMPILE:-riscv64-unknown-elf-}
mkdir "$out/division"
cd "$out/division"
"${prefix}gcc" -march=rv32im -mabi=ilp32 -nostdlib -static -Wl,--build-id=none \
    -T "$port/link.ld" "$port/division.S" -o division.elf
"${prefix}objcopy" -O binary -j .text division.elf imem.bin
python3 - <<'PY'
from pathlib import Path
import struct
data = Path("imem.bin").read_bytes()
Path("imem.hex").write_text("".join("%08x\n" % w for w in struct.iter_unpack("<I", data.ljust(32768,b"\0"))))
Path("dmem.hex").write_text("00000000\n" * 8192)
PY
for cfg in "$@"; do
    "$out/$cfg/model/Vcoremark_tb" 50000000 1 0 100000 > "$cfg.txt"
    grep -Eq '^RTL cycles=[0-9]+ retired=641 mul=0 div=256 ' "$cfg.txt"
    echo "Division $cfg $(cat "$cfg.txt")"
done
