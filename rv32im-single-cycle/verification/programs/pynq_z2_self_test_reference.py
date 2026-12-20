"""Generate the board program's architectural trace using the validated oracle."""
from pathlib import Path
from rv32im_core_reference import BASE_INSTRUCTIONS, simulate

directory = Path(__file__).resolve().parent
words = [int(word, 16) for word in (directory / "pynq_z2_self_test.hex").read_text().splitlines()]
assert len(words) == 256
rows, coverage, branches, memory, regs = simulate(words, 0, 0)
assert rows[-1][-1] == 10
assert coverage == BASE_INSTRUCTIONS - {"ecall"}
assert len(branches) == 12
assert regs[31] == 0x600DCAFE
assert int.from_bytes(bytes(memory[0x1028 + i] for i in range(4)), "little") == regs[31]
(directory / "pynq_z2_self_test_expected.txt").write_text(
    "".join(" ".join(f"{value:x}" for value in row) + "\n" for row in rows)
)
print(f"Board program: {len(rows)-1} commits, {len(coverage)} mnemonics, signature {regs[31]:08x}")
