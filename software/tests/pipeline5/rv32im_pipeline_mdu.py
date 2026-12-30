"""MDU programs for the pipeline, checked by the Lab 02 RV32IM interpreter.

prepare   build images.txt and the per-program files used by the interpreter
check     compare trace.txt and bus.txt
images    write every program word to imem.hex for synthesis
"""
import json
import subprocess
import sys
from pathlib import Path

import rv32i_pipeline_regression as rv32i

sys.path.insert(0, str(Path(__file__).resolve().parents[3] /
                       "verification/cores/multi_cycle/reference"))
from rv32im import Machine

M_OPS = "mul mulh mulhsu mulhu div divu rem remu".split()
# Exit status of every program is its trace. Data words follow the TB.
FIRST, LAST = 0x80ff7f01, 0x12345678


def mdu_programs():
    base = ["lui x1,0x10", "lui x31,0x18"]
    lines = []
    for a, b in [(-1, -1), (-13, 3), (13, -3), (-13, -3), (13, 3), (13, 0), (-13, 0), (0, 0),
                 (-2147483648, -1), (-2147483648, 1), (1, -2147483648), (2147483647, 1), (-1, 2)]:
        lines += [f"li x1,{a}", f"li x2,{b}"]
        lines += [f"{op} x{i},x1,x2" for i, op in enumerate(M_OPS, 3)]
    yield "m_corners", lines + ["ebreak"]
    yield "m_chain", ["li x2,-100", "li x3,7", "mul x4,x2,x3", "mul x5,x4,x4", "div x6,x5,x3",
                      "rem x7,x6,x4", "add x8,x7,x6", "divu x8,x8,x8", "mulhu x9,x5,x2",
                      "mul x0,x9,x9", "add x10,x0,x9", "div x0,x9,x3", "remu x11,x2,x0",
                      "divu x12,x11,x0", "sub x13,x12,x11", "ebreak"]
    yield "m_memory", base + ["li x5,1000", "li x6,-3", "lw x2,0(x1)", "mul x3,x2,x6",
                              "lw x4,0(x1)", "div x4,x4,x6", "sw x4,-4(x31)", "lw x7,-4(x31)",
                              "rem x7,x5,x7", "lw x8,0(x1)", "mulh x9,x8,x8", "sw x9,0(x1)",
                              "lbu x10,0(x1)", "divu x11,x5,x10", "sb x11,1(x1)", "lw x12,0(x1)",
                              "ebreak"]
    yield "m_drain", base + ["li x5,-1000", "li x6,7", "sw x5,0(x1)", "lw x2,0(x1)",
                             "div x3,x5,x6", "sw x6,-4(x31)", "div x4,x5,x6", "lw x7,-4(x31)",
                             "mul x8,x5,x6", "addi x9,x7,1", "sw x9,0(x1)", "rem x10,x5,x6",
                             "add x11,x10,x2", "ebreak"]
    yield "m_control", base + ["li x5,5", "li x6,1", "li x7,0", "mul x6,x6,x5", "add x7,x7,x6",
                               "addi x5,x5,-1", "bne x5,x0,.-12", "beq x0,x0,.+12",
                               "div x7,x7,x0", "sw x7,0(x1)", "mul x8,x6,x6", "div x9,x8,x8",
                               "beq x9,x9,.+8", "mul x7,x0,x0", "auipc x10,0", "li x11,4",
                               "mul x12,x11,x11", "add x10,x10,x12", "jalr x13,8(x10)",
                               "div x7,x0,x0", "sw x0,0(x1)", "sw x7,-4(x31)", "ebreak"]
    young = ["div x3,x5,x6", "sw x3,0(x1)", "mul x4,x5,x6", "ebreak"]
    values = ["li x5,-1000", "li x6,7"]
    yield "m_after_ecall", base + values + ["ecall"] + young
    yield "m_after_illegal", base + values + [".word 0xffffffff"] + young
    yield "m_after_align", base + values + ["lw x3,1(x1)"] + young
    yield "m_after_range", base + values + ["sw x5,-4(x1)"] + young
    yield "m_after_target", base + values + ["jal x3,.+6"] + young
    for name, last in [("ecall", "ecall"), ("illegal", ".word 0"), ("range", "lw x9,-4(x1)"),
                       ("target", "jalr x9,2(x0)")]:
        yield f"m_before_{name}", base + values + ["sw x6,0(x1)", "div x3,x5,x6", last] + young


def programs():
    """RV32I programs except the encodings that ENABLE_M makes legal."""
    skipped = {f"illegal_{0x02000033 | f << 12:08x}" for f in range(8)} | {"young_illegal"}
    for name, lines in rv32i.lab02.programs():
        if name not in skipped:
            yield name, lines
    yield from mdu_programs()


def prepare():
    cases = list(programs())
    data = [0] * 8192
    data[0], data[-1] = FIRST, LAST
    dmem = "".join(f"{word:08x}\n" for word in data)
    with open("images.txt", "w") as images:
        print(len(cases), file=images)
        for name, lines in cases:
            Path(name + ".S").write_text(".option norvc\n.option norelax\n.text\n" +
                                         "\n".join(lines) + "\n")
            subprocess.run(["riscv64-unknown-elf-as", "-march=rv32im", "-mabi=ilp32",
                            "-o", name + ".o", name + ".S"], check=True)
            subprocess.run(["riscv64-unknown-elf-objcopy", "-O", "binary", "-j", ".text",
                            name + ".o", name + ".bin"], check=True)
            blob = Path(name + ".bin").read_bytes()
            words = [blob[i:i+4][::-1].hex() for i in range(0, len(blob), 4)]
            Path(name + ".imem.hex").write_text("\n".join(words) + "\n")
            Path(name + ".dmem.hex").write_text(dmem)
            print(len(words), *words, sep="\n", file=images)
    Path("cases.json").write_text(json.dumps([name for name, _ in cases]))
    print(f"{len(cases)} images, {len(list(mdu_programs()))} MDU programs")


def images():
    """All program words, so synthesis cannot treat instruction bits as constant."""
    prepare()
    words = []
    for name, _ in programs():
        words += Path(name + ".imem.hex").read_text().split()
    if len(words) > 8192:
        raise SystemExit("Too many program words")
    Path("imem.hex").write_text("\n".join(words) + "\n")


def model(name, limit=1000):
    machine, events, coverage = Machine(name), [], set()
    while len(events) < limit:
        e = machine.step(coverage)
        if e[1] == "halt":
            _, _, order, cause, pc, word, addr, valid = e
            return events + [("halt", cause, pc, word, addr, valid,
                              machine.mem[0], machine.mem[-1])], coverage, machine.mem
        _, order, pc, word, nxt, we, rd, value, addr, rm, wm, raw, data = e
        events.append((order, pc, word, nxt, (rd, value) if we else None,
                       addr if rm | wm else None, rm, wm,
                       raw if rm else None, data if wm else None))
    raise SystemExit(f"{name} reference timeout")


def compare(names, kind, limit=1000):
    """Match every pass of every program. Yield each name, its events and coverage."""
    traces = rv32i.group(rv32i.rows("trace.txt"), 2)
    bus = rv32i.group(rv32i.rows("bus.txt"), 2)
    memory = rv32i.group(rv32i.rows("memory.txt"), 2)   # empty without DATA_IMAGE
    wanted = {(p, i) for p in range(rv32i.PASSES) for i in range(len(names))}
    if set(traces) != wanted or set(bus) - wanted:
        raise SystemExit("Missing or surplus cases")
    totals = {}
    for index, name in enumerate(names):
        events, coverage, final = model(name, limit)
        final = {i: word for i, word in enumerate(final) if word}
        accesses = [(e[5] & ~3, e[7], e[9]) for e in events[:-1] if e[6] | e[7]]
        for p in range(rv32i.PASSES):
            where = f"pass {p} {name}"
            actual = [rv32i.normalize(f[1:], where) for f in traces[p, index]]
            for n, (want, got) in enumerate(zip(events, actual)):
                if want != got:
                    raise SystemExit(f"{where} event {n}\nexpected {want}\nactual   {got}")
            if len(actual) != len(events):
                raise SystemExit(f"{where} has {len(actual)} events, expected {len(events)}")
            ram = []
            for word, strobe, data in bus.get((p, index), []):
                mask = int(strobe, 16)
                ram.append((rv32i.BASE + 4*int(word, 16), mask,
                            int(data, 16) & rv32i.lanes(mask) if mask else None))
            if ram != accesses:
                raise SystemExit(f"{where} RAM accesses\nexpected {accesses}\nactual   {ram}")
            if memory and final != {int(i, 16): int(word, 16)
                                    for i, word in memory.get((p, index), [])}:
                raise SystemExit(f"{where} final data memory")
            total = totals.setdefault((p, kind(name)), [0, 0, 0, 0])
            total[0] += 1
            total[1] += len(events) - 1
            total[2] += sum(1 for a in accesses if a[1])
            total[3] += sum(int(f[0]) for f in traces[p, index][:-1])
        print(f"checked {name}")
        yield name, events, coverage
    for (p, group), (cases, commits, writes, cycles) in sorted(totals.items()):
        print(f"pass {p} {group}: {cases} cases {commits} commits {writes} writes {cycles} cycles")


def check():
    mdu = {name for name, _ in mdu_programs()}
    seen_ops = set()
    for _, _, coverage in compare([name for name, _ in programs()],
                                  lambda name: "MDU" if name in mdu else "RV32I"):
        seen_ops |= {item for item in coverage if item in M_OPS}
    if seen_ops != set(M_OPS):
        raise SystemExit(f"Missing {set(M_OPS) - seen_ops}")
    print("PASS: RV32IM retirement matches reference, 8 M mnemonics")


if __name__ == "__main__":
    {"prepare": prepare, "check": check, "images": images}[sys.argv[1]]()
