"""Create an independent architectural trace oracle for rv32im_core_test.S."""
from pathlib import Path

MASK = 0xFFFFFFFF
BASE = 0x1000
LIMIT = BASE + 1024
# Numeric reason values are the documented external interface contract.
SCENARIOS = [
    ("complete_program", 0x000, 10),
    ("ecall", 0x200, 9),
    ("illegal_zero", 0x220, 3),
    ("reserved_after_m", 0x240, 3),
    ("unsupported_csr", 0x260, 3),
    ("misaligned_reset_pc", 0x202, 1),
    ("jump_outside_imem", 0x280, 2),
    ("taken_branch_misaligned", 0x2A0, 4),
    ("untaken_branch_misaligned", 0x2C0, 10),
    ("jal_misaligned", 0x2E0, 4),
    ("jalr_misaligned", 0x300, 4),
    ("load_word_misaligned", 0x320, 5),
    ("store_halfword_misaligned", 0x340, 6),
    ("load_access_fault", 0x360, 7),
    ("store_access_fault", 0x380, 8),
    ("store_alignment_priority", 0x3A0, 6),
    ("illegal_store", 0x3C0, 3),
    ("load_halfword_misaligned", 0x3E0, 5),
    ("store_word_misaligned", 0x3EC, 6),
    ("reset_outside_imem", 0x400, 2),
]
BASE_INSTRUCTIONS = set(
    "lui auipc jal jalr beq bne blt bge bltu bgeu lb lh lw lbu lhu sb sh sw "
    "addi slti sltiu xori ori andi slli srli srai "
    "add sub sll slt sltu xor srl sra or and fence ecall ebreak "
    "mul mulh mulhsu mulhu div divu rem remu".split()
)


def signed(value, width=32):
    return value - (1 << width) if value & (1 << (width - 1)) else value


def calculate(name, a, b):
    """Use mathematical integer operations followed by RV32 truncation."""
    operations = {
        "add": lambda: a + b, "sub": lambda: a - b,
        "and": lambda: a & b, "or": lambda: a | b, "xor": lambda: a ^ b,
        "sll": lambda: a << (b % 32), "srl": lambda: a >> (b % 32),
        "sra": lambda: signed(a) >> (b % 32),
        "slt": lambda: int(signed(a) < signed(b)), "sltu": lambda: int(a < b),
    }
    return operations[name]() & MASK


def m_result(name, a, b):
    """Independent arbitrary-precision RV32M architectural semantics."""
    sa, sb = signed(a), signed(b)
    if name == "mul":
        return (a * b) & MASK
    if name in ("mulh", "mulhsu", "mulhu"):
        first = a if name == "mulhu" else sa
        second = sb if name == "mulh" else b
        return ((first * second) >> 32) & MASK
    if b == 0:
        return MASK if name in ("div", "divu") else a
    if name in ("divu", "remu"):
        quotient, remainder = divmod(a, b)
    else:
        quotient = abs(sa) // abs(sb)
        if (sa < 0) != (sb < 0):
            quotient = -quotient
        remainder = sa - quotient * sb
    return (quotient if name in ("div", "divu") else remainder) & MASK


def simulate(words, scenario, start):
    regs = [0] + [None] * 31
    memory = {}
    pc = start
    rows = []
    coverage = set()
    branch_outcomes = set()

    def reg(index):
        value = regs[index]
        assert value is not None, f"scenario {scenario}: x{index} uninitialized at {pc:08x}"
        return value

    for _ in range(200):
        word = words[pc // 4] if pc % 4 == 0 and pc < len(words) * 4 else 0
        opcode, rd, f3 = word & 127, (word >> 7) & 31, (word >> 12) & 7
        rs1, rs2, f7 = (word >> 15) & 31, (word >> 20) & 31, word >> 25
        immediate = signed(word >> 20, 12)
        next_pc = (pc + 4) & MASK
        reason = 0
        mnemonic = "fetch_fault"
        result = None
        read = write = address = wdata = strobe = 0
        target_selected = False

        if pc % 4:
            reason = 1
        elif pc >= len(words) * 4:
            reason = 2
        elif opcode in (0x37, 0x17):
            mnemonic = "lui" if opcode == 0x37 else "auipc"
            result = (word & 0xFFFFF000) + (pc if opcode == 0x17 else 0)
        elif opcode == 0x6F:
            mnemonic = "jal"
            offset = ((word >> 31) << 20) | (((word >> 12) & 255) << 12)
            offset |= ((word >> 20) & 1) << 11 | ((word >> 21) & 1023) << 1
            result, next_pc = next_pc, (pc + signed(offset, 21)) & MASK
            target_selected = True
        elif opcode == 0x67 and f3 == 0:
            mnemonic = "jalr"
            result, next_pc = next_pc, (reg(rs1) + immediate) & 0xFFFFFFFE
            target_selected = True
        elif opcode == 0x63 and f3 in (0, 1, 4, 5, 6, 7):
            names = {0: "beq", 1: "bne", 4: "blt", 5: "bge", 6: "bltu", 7: "bgeu"}
            mnemonic = names[f3]
            a, b = reg(rs1), reg(rs2)
            taken = {0: a == b, 1: a != b, 4: signed(a) < signed(b),
                     5: signed(a) >= signed(b), 6: a < b, 7: a >= b}[f3]
            branch_outcomes.add((mnemonic, taken))
            if taken:
                offset = ((word >> 31) << 12) | (((word >> 7) & 1) << 11)
                offset |= ((word >> 25) & 63) << 5 | ((word >> 8) & 15) << 1
                next_pc = (pc + signed(offset, 13)) & MASK
                target_selected = True
        elif (opcode == 3 and f3 in (0, 1, 2, 4, 5)) or (opcode == 0x23 and f3 in (0, 1, 2)):
            read, write = int(opcode == 3), int(opcode == 0x23)
            mnemonic = ({0:"lb", 1:"lh", 2:"lw", 4:"lbu", 5:"lhu"} if read else
                        {0:"sb", 1:"sh", 2:"sw"})[f3]
            size = 1 << (f3 % 4)
            offset = immediate if read else signed((f7 << 5) | rd, 12)
            address = (reg(rs1) + offset) & MASK
            if address % size:
                reason = 5 if read else 6
            elif not (BASE <= address and address + size <= LIMIT):
                reason = 7 if read else 8
            elif read:
                value = int.from_bytes(bytes(memory[address+i] for i in range(size)), "little")
                result = signed(value, size*8) if f3 < 2 else value
            else:
                value = reg(rs2) & ((1 << (size*8)) - 1)
                for i, byte in enumerate(value.to_bytes(size, "little")):
                    memory[address+i] = byte
                lane = address % 4
                strobe = ((1 << size) - 1) << lane
                wdata = value << (lane*8)
        elif opcode == 0x33 and f7 == 1:
            mnemonic = ["mul", "mulh", "mulhsu", "mulhu", "div", "divu", "rem", "remu"][f3]
            result = m_result(mnemonic, reg(rs1), reg(rs2))
        elif opcode == 0x33 and (f7 == 0 or (f7 == 32 and f3 in (0, 5))):
            mnemonic = ["add", "sll", "slt", "sltu", "xor", "srl", "or", "and"][f3]
            if f7:
                mnemonic = "sub" if f3 == 0 else "sra"
            result = calculate(mnemonic, reg(rs1), reg(rs2))
        elif opcode == 0x13 and (f3 not in (1, 5) or f7 == 0 or (f3 == 5 and f7 == 32)):
            op = ["add", "sll", "slt", "sltu", "xor", "srl", "or", "and"][f3]
            if f3 == 5 and f7 == 32:
                op = "sra"
            mnemonic = "sltiu" if op == "sltu" else op + "i"
            result = calculate(op, reg(rs1), immediate & MASK)
        elif opcode == 0x0F and f3 == 0:
            mnemonic = "fence"
        elif word in (0x00000073, 0x00100073):
            mnemonic, reason = ("ecall", 9) if word == 0x73 else ("ebreak", 10)
        else:
            mnemonic, reason = "illegal", 3

        if target_selected and next_pc % 4:
            reason = 4

        if mnemonic in BASE_INSTRUCTIONS and (not reason or reason in (9, 10)):
            coverage.add(mnemonic)

        if reason:
            rows.append((scenario, pc, word, pc, 0, 0, 0, 0, 0, 0, 0, 0, 0, reason))
            return rows, coverage, branch_outcomes, memory, regs

        we = int(result is not None and rd != 0)
        if we:
            regs[rd] = result & MASK
        rows.append((scenario, pc, word, next_pc, 1, we, rd if we else 0,
                     regs[rd] if we else 0, read, write, address, wdata, strobe, 0))
        pc = next_pc
    raise AssertionError(f"scenario {scenario}: did not stop")


def main():
    directory = Path(__file__).resolve().parent
    words = [int(line, 16) for line in (directory/"rv32im_core_test.hex").read_text().splitlines()]
    assert len(words) == 256
    all_rows = []
    coverage = set()
    branches = set()
    summaries = []
    for index, (name, start, expected_reason) in enumerate(SCENARIOS):
        rows, instructions, outcomes, memory, regs = simulate(words, index, start)
        assert rows[-1][-1] == expected_reason, (name, rows[-1])
        if index == 0:
            signature = [int.from_bytes(bytes(memory[BASE+i+j] for j in range(4)), "little")
                         for i in range(0, 40, 4)]
            assert signature == [0xFFFF0701, 0xFFFF0701, 18, 0, 0xFFFFFFEB, 0x80000000,
                                 0, 0xFFFFFFFF, 0xFFFFFFF9, 0xFFFFFFFE], signature
            assert regs[0] == 0 and regs[28] == 18
        all_rows.extend(rows)
        coverage.update(instructions)
        branches.update(outcomes)
        summaries.append(f"{index:02d} {name:28} reset={start:08x} commits={len(rows)-1} reason={expected_reason}")
    assert coverage == BASE_INSTRUCTIONS, BASE_INSTRUCTIONS - coverage
    assert branches == {(name, taken) for name in ("beq", "bne", "blt", "bge", "bltu", "bgeu")
                        for taken in (False, True)}
    # Text fixture columns: scenario, pc, instr, next_pc, commit_valid,
    # reg_write, rd, wdata, dmem_ren, dmem_wen, addr, store_data, strobe, reason.
    (directory/"rv32im_core_expected.txt").write_text(
        "".join(" ".join(f"{value:x}" for value in row) + "\n" for row in all_rows))
    (directory/"rv32im_core_scenarios.txt").write_text("\n".join(summaries) + "\n")
    (directory/"rv32im_core_coverage.txt").write_text(
        "Executed/stopped RV32IM mnemonics: " + ", ".join(sorted(coverage)) + "\n" +
        "All six conditional branches exercised taken and untaken.\n")
    print("\n".join(summaries))
    print(f"{len(SCENARIOS)} scenarios, {len(all_rows)} expected edge observations, "
          f"{len(coverage)} RV32IM instructions covered")


if __name__ == "__main__":
    main()
