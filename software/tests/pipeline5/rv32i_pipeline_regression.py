"""Reuse the Lab 02 RV32I programs and reference for the pipeline.

prepare BASELINE   build the images and confirm they match the Lab 02 run
images             write every program word to imem.hex for synthesis
check BASELINE     compare trace.txt and bus.txt with the reference and Lab 02
Fixed Lab 02 latencies are ignored. Every other valid field must match.
"""
import sys
from itertools import chain
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] /
                       "software/tests/multi_cycle"))
import rv32i_regression as lab02

PASSES = 4
BASE = lab02.BASE
shared = list(lab02.programs())


def hazards():
    """Dependences, wrong paths and faults that Lab 02 could not expose.

    The reference defines only the first and last data words.
    """
    base = ["lui x1,0x10", "addi x2,x0,7", "lui x31,0x18"]
    yield "raw_distance", ["addi x1,x0,1", "add x1,x1,x1", "add x1,x1,x1", "add x2,x1,x1",
                           "add x3,x2,x1", "add x4,x1,x2", "sub x5,x4,x3", "add x6,x4,x1",
                           "add x7,x6,x5", "addi x0,x7,5", "add x8,x0,x0", "ebreak"]
    yield "load_use", base + ["lw x3,0(x1)", "add x4,x3,x3", "lw x5,0(x1)", "addi x6,x0,1",
                              "add x7,x5,x6", "lw x8,0(x1)", "sw x8,-4(x31)", "lbu x9,0(x1)",
                              "add x9,x9,x1", "sb x2,0(x9)", "lw x0,0(x1)", "add x10,x0,x2",
                              "lw x11,-4(x31)", "addi x11,x0,3", "add x12,x11,x11", "ebreak"]
    yield "load_control", base + ["sw x2,-4(x31)", "lw x3,-4(x31)", "beq x3,x2,.+12",
                                  "sw x0,0(x1)", "addi x4,x0,1", "addi x5,x0,52",
                                  "sw x5,-4(x31)", "lw x6,-4(x31)", "jalr x7,0(x6)",
                                  "sw x0,0(x1)", "add x8,x7,x6", "lw x9,-4(x31)",
                                  "bne x9,x5,.-8", "ebreak"]
    yield "wrong_path", base + ["jal x3,.+12", "sw x0,0(x1)", "lw x2,1(x1)",
                                "beq x0,x0,.+8", ".word 0xffffffff", "jal x4,.+8",
                                "jal x5,.-32", "add x6,x3,x4", "sw x6,-4(x31)",
                                "lw x7,-4(x31)", "ecall", "sw x0,0(x1)"]
    young = ["sw x2,0(x1)", "addi x2,x0,99", "jal x5,.-8"]
    yield "young_ecall", base + ["ecall"] + young
    yield "young_illegal", base + [".word 0x02208033"] + young
    yield "young_load_align", base + ["lw x3,1(x1)"] + young
    yield "young_load_range", base + ["lw x3,-4(x1)"] + young
    yield "young_store_align", base + ["sw x2,4(x2)"] + young
    yield "young_store_range", base + ["sw x2,1(x2)"] + young
    yield "young_target", base + ["jal x3,.+6"] + young
    yield "older_store", base + ["sw x2,-4(x31)", "sw x2,-8(x1)"] + young


extra = list(hazards())
lab02.programs = lambda: chain(shared, extra)


def rows(path):
    with open(path) as lines:
        return [line.split() for line in lines]


def prepare(baseline):
    lab02.prepare()
    ours = Path("images.txt").read_text().split()[1:]
    theirs = (baseline / "images.txt").read_text().split()
    if int(theirs[0]) != len(shared) or ours[:len(theirs)-1] != theirs[1:]:
        raise SystemExit("Lab 02 images differ")
    print(f"{len(shared)} shared images identical, {len(extra)} pipeline programs")


def images():
    lab02.prepare()
    blob = b"".join(Path(name + ".bin").read_bytes() for name, _ in lab02.programs())
    Path("imem.hex").write_text("".join(blob[i:i+4][::-1].hex() + "\n"
                                        for i in range(0, len(blob), 4)))


def lanes(mask):
    return sum(255 << (8*i) for i in range(4) if mask & (1 << i))


def retired(fields, where):
    """Normalize order..wdata, keeping only the fields valid for this event."""
    order, pc, instr, nxt, we = (int(v, 16) for v in fields[:5])
    rd = (int(fields[5], 16), int(fields[6], 16)) if we else None
    rmask, wmask = int(fields[8], 16), int(fields[9], 16)
    if rmask and wmask:
        raise SystemExit(f"{where} reads and writes")
    addr = int(fields[7], 16) if rmask | wmask else None
    # Only selected bytes are defined. A store trace has no read data.
    rdata = int(fields[10], 16) & lanes(rmask) if rmask else None
    wdata = int(fields[11], 16) & lanes(wmask) if wmask else None
    return order, pc, instr, nxt, rd, addr, rmask, wmask, rdata, wdata


def reference(event):
    if event[1] == "halt":
        return tuple(event[1:])
    _, order, pc, instr, nxt, we, rd, value, addr, rm, wm, raw, data = event
    return (order, pc, instr, nxt, (rd, value) if we else None, addr, rm, wm,
            raw & lanes(rm) if rm else None, data & lanes(wm) if wm else None)


def normalize(fields, where):
    try:
        if fields[0] == "halt":
            return ("halt", *(int(v, 16) for v in fields[1:]))
        return retired(fields, where)
    except ValueError as error:
        raise SystemExit(f"{where} unknown value in {fields}") from error


def group(table, keys):
    result = {}
    for fields in table:
        result.setdefault(tuple(int(v) for v in fields[:keys]), []).append(fields[keys:])
    return result


def check(baseline):
    traces, bus = group(rows("trace.txt"), 2), group(rows("bus.txt"), 2)
    old = group(rows(baseline / "trace.txt"), 1)
    names = [name for name, _ in lab02.programs()]
    wanted = {(p, i) for p in range(PASSES) for i in range(len(names))}
    if set(traces) != wanted or set(bus) - wanted or set(old) != {(i,) for i in range(len(shared))}:
        raise SystemExit("Missing or surplus cases")
    coverage = set()
    totals = {}
    table = []
    for index, (name, lines) in enumerate(lab02.programs()):
        events = [reference(e) for e in lab02.events(name, lines, coverage)]
        if index < len(shared):
            lab02_events = [normalize(f[1:], f"Lab 02 {name}") for f in old[index,]]
            if lab02_events != events:
                raise SystemExit(f"Lab 02 {name} differs from the reference")
        accesses = [(e[5] & ~3, e[7], e[9]) for e in events[:-1] if e[6] | e[7]]
        for p in range(PASSES):
            where = f"pass {p} {name}"
            actual = [normalize(f[1:], where) for f in traces[p, index]]
            for n, (want, got) in enumerate(zip(events, actual)):
                if want != got:
                    raise SystemExit(f"{where} event {n}\nexpected {want}\nactual   {got}")
            if len(actual) != len(events):
                raise SystemExit(f"{where} has {len(actual)} events, expected {len(events)}")
            # Accepted RAM accesses, in order, including the real byte enables.
            seen = []
            for word, strobe, data in bus.get((p, index), []):
                mask = int(strobe, 16)
                seen.append((BASE + 4*int(word, 16), mask,
                             int(data, 16) & lanes(mask) if mask else None))
            if seen != accesses:
                raise SystemExit(f"{where} RAM accesses\nexpected {accesses}\nactual   {seen}")
            key = p, index < len(shared)
            total = totals.setdefault(key, [0, 0, 0, 0])
            total[0] += 1
            total[1] += len(events) - 1
            total[2] += sum(1 for a in accesses if a[1])
            total[3] += sum(int(f[0]) for f in traces[p, index][:-1])
        if index < len(shared):
            table.append((index, name, len(events)-1,
                          sum(int(f[0]) for f in old[index,][:-1]),
                          sum(int(f[0]) for f in traces[0, index][:-1])))
        print(f"checked {name}")
    required = lab02.NORMAL | {(op, t) for op in lab02.BRANCHES for t in (False, True)}
    if required - coverage:
        raise SystemExit(f"Missing {required - coverage}")
    with open("cycles.txt", "w") as out:
        print("id program commits lab02_cycles pipeline_cycles", file=out)
        for row in table:
            print(*row, file=out)
    for (p, is_shared), (cases, commits, writes, cycles) in sorted(totals.items()):
        kind = "shared" if is_shared else "pipeline"
        print(f"pass {p} {kind}: {cases} cases {commits} commits {writes} writes "
              f"{cycles} cycles CPI {cycles/commits:.3f}")
    print(f"Lab 02 shared: {sum(r[2] for r in table)} commits {sum(r[3] for r in table)} cycles")
    print(f"PASS: retirement matches reference and Lab 02, {len(lab02.NORMAL)} mnemonics, "
          "12 branch outcomes")


if __name__ == "__main__":
    {"prepare": prepare, "images": images, "check": check}[sys.argv[1]](
        *map(Path, sys.argv[2:]))
