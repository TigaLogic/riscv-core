"""Build the board ROM image and its expected trace from the Lab 02 reference."""
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parents[2] / "verification/cores/multi_cycle/reference"))
from rv32im import NORMAL, Machine  # noqa: E402

raw = Path("program.bin").read_bytes()
assert len(raw) % 4 == 0 and len(raw) <= 32768, len(raw)
code = [int.from_bytes(raw[i:i+4], "little") for i in range(0, len(raw), 4)]
image = code + [0] * (8192 - len(code))
Path("pynq_z2_self_test.hex").write_text("".join(f"{w:08x}\n" for w in image))
Path("board.imem.hex").write_text("".join(f"{w:08x}\n" for w in image))
Path("board.dmem.hex").write_text("00000000\n" * 8192)

machine, rows, ops, total = Machine("board"), [], set(), 0
while True:
    row = machine.step(ops)
    total += row[0]
    if row[1] == "halt":
        cycles, _, order, cause, pc, word, addr, _ = row
        assert (cause, order) == (9, len(rows)), row
        break
    assert row[1] == len(rows) < 5000
    rows.append([row[0]] + row[2:])
assert machine.mem[10] == machine.regs[31] == 0x600DCAFE
rows.append([cycles, pc, word, 0, 0, 0, cause, addr, 0, 0, 0, 0])
names = {op for op in ops if isinstance(op, str)}
missing = NORMAL - names
assert not missing, missing
# Row zero holds the commit count and a jump from address 4 to the failure
# routine, used by the testbench. The last row describes the stop.
symbols = dict(reversed(line.split()[::2]) for line in Path("symbols.txt").read_text().splitlines())
offset = int(symbols["fail"], 16) - 4
jump = (offset & 0xff000) | ((offset >> 11 & 1) << 20) | ((offset >> 1 & 0x3ff) << 21) | 0x6f
lines = [[len(rows) - 1, jump] + [0] * 10] + rows
assert len(lines) <= 1024
lines += [[0] * 12] * (1024 - len(lines))
Path("expected.hex").write_text(
    "".join("".join(f"{v & 0xffffffff:08x}" for v in line) + "\n" for line in lines))
Path("summary.txt").write_text(
    f"words={len(code)} commits={len(rows)-1} cycles={total} "
    f"mnemonics={len(NORMAL)} stop_pc={pc:08x}\n")
print(Path("summary.txt").read_text(), end="")
