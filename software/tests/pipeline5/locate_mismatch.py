"""Find the first difference between one simulator's logs and the reference.

locate_mismatch.py SIM_DIR   SIM_DIR holds cases.json, the images, trace.txt,
                             bus.txt and simulation.log of an RV32IM run

Programs are checked in simulation order. The report goes to first_mismatch.txt
and .json. Exit status: 0 no difference, 1 difference found.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

import rv32i_pipeline_regression as rv32i
from rv32im_pipeline_hazards import sources
from rv32im_pipeline_mdu import model
from rv32im import decode

STALLS = ["none", "random", "long data and retirement", "random with a reset"]
RAW = "order pc instr next_pc rd_we rd rd_data address read_mask write_strobe read_data write_data".split()
EVENT = "order pc instr next_pc rd_write address read_mask write_strobe read_data write_data".split()
HALT = "kind cause pc instr address instr_valid first_word last_word".split()


def listing(name):
    """Disassembly by address. The linked file resolves labels if there is one."""
    path = next(p for p in (Path(name + ".elf"), Path(name + ".o")) if p.exists())
    text = subprocess.run(["riscv64-unknown-elf-objdump", "-d", "-M", "no-aliases,numeric", path],
                          check=True, capture_output=True, text=True).stdout
    rows = re.findall(r"^\s*([0-9a-f]+):\s+[0-9a-f]+\s+(.*)$", text, re.M)
    return {int(pc, 16): re.sub(r"\s+", " ", code.split("#")[0].split("<")[0]).strip()
            for pc, code in rows}


def show(value):
    if isinstance(value, tuple):
        return "x{} = {:08x}".format(*value)
    return f"{value:08x}" if isinstance(value, int) else str(value)


def difference(want, raw):
    """Name, expected and actual value of the first wrong field, or None."""
    try:
        got = rv32i.normalize(raw, "")
    except SystemExit:
        names = HALT if raw[0] == "halt" else RAW
        return next((n, "known value", v) for n, v in zip(names, raw) if re.search("[xz]", v))
    if (want[0] == "halt") != (got[0] == "halt"):
        return "kind", *("stop" if e[0] == "halt" else "retirement" for e in (want, got))
    for name, a, b in zip(HALT if want[0] == "halt" else EVENT, want, got):
        if a != b:
            return name, show(a), show(b)
    return None


def fatal():
    """Pass, case, message and time in ps of a testbench failure."""
    path = Path("simulation.log")
    if not path.exists():
        return None
    text = path.read_text()
    found = re.search(r"^(?:FATAL: \S+:\d+: |Fatal: )(.*)\n\s*Time: (\d+)(?: (ps|ns))?", text, re.M)
    if not found:
        return None
    where = re.search(r"pass (\d+) case (\d+)", found[1])
    time = int(found[2])*(1000 if found[3] == "ns" else 1)
    return (*(map(int, where.groups()) if where else (None, None)), found[1], time)


def ram_difference(events, accesses):
    """Event number, expected and actual access of the first wrong RAM access."""
    wanted = [(n, (e[5] & ~3, e[7], e[9])) for n, e in enumerate(events[:-1]) if e[6] | e[7]]
    seen = []
    for word, strobe, data in accesses:
        if re.search("[xz]", word + strobe + data):
            seen.append((word, strobe, data))
            continue
        mask = int(strobe, 16)
        seen.append((rv32i.BASE + 4*int(word, 16), mask,
                     int(data, 16) & rv32i.lanes(mask) if mask else None))
    for k in range(max(len(wanted), len(seen))):
        want = wanted[k][1] if k < len(wanted) else None
        got = seen[k] if k < len(seen) else None
        if want != got:
            return wanted[k][0] if k < len(wanted) else len(events) - 1, want, got
    return None


def access(value):
    if value is None:
        return "none"
    address, strobe, data = value
    if isinstance(address, str):
        return f"word {address} strobe {strobe} data {data}"
    return f"write {address:08x} strobe {strobe:04b} data {data:08x}" if strobe else f"read {address:08x}"


def first(names):
    """The first failing program as a dictionary, or None.

    Of a wrong RAM access and a wrong retirement, the earlier instruction counts. A testbench failure is
    reported by itself only when the logs up to it agree with the reference.
    """
    traces = rv32i.group(rv32i.rows("trace.txt"), 2)
    bus = rv32i.group(rv32i.rows("bus.txt"), 2)
    memory = rv32i.group(rv32i.rows("memory.txt"), 2)   # empty without DATA_IMAGE
    stop = fatal()
    if stop and stop[0] is None:            # The message has no location.
        last = max(traces, default=(0, 0))
        stop = (*last, *stop[2:])
    order = set(traces) | ({stop[:2]} if stop else set())
    for p, i in sorted(order):
        events, _, final = model(names[i], 10000)
        rows = traces.get((p, i), [])
        found = {"pass": p, "case": i, "name": names[i]}
        failed = stop and stop[:2] == (p, i)
        if failed:
            found.update(testbench=stop[2], time_ps=stop[3])

        def report(event, field, expected, actual):
            return dict(found, event=event, field=field, expected=expected, actual=actual,
                        cycle=sum(int(r[0]) for r in rows[:event+1]))

        wrong = next(((n, d) for n, (want, row) in enumerate(zip(events, rows))
                      if (d := difference(want, row[1:]))), None)
        ram = ram_difference(events, bus.get((p, i), []))
        # After a testbench failure, accesses that did not happen yet are not wrong.
        if ram and ram[2] is None and ram[0] >= len(rows):
            ram = None
        # A missing access says less than the wrong retirement that explains it.
        if ram and (wrong is None or ram[0] < wrong[0] or (ram[0] == wrong[0] and ram[2])):
            return report(ram[0], "RAM access", access(ram[1]), access(ram[2]))
        if wrong:
            return report(wrong[0], *wrong[1])
        if failed:
            return report(min(len(rows), len(events) - 1), "testbench check", "no failure", stop[2])
        if len(rows) != len(events):
            return report(min(len(rows), len(events) - 1), "event count",
                          str(len(events)), str(len(rows)))
        got = {int(k, 16): word for k, word in memory.get((p, i), [])}
        for k in range(len(final) if memory else 0):
            if got.get(k, "00000000") != f"{final[k]:08x}":
                return report(len(events) - 1, f"final memory at {rv32i.BASE + 4*k:08x}",
                              f"{final[k]:08x}", got.get(k, "00000000"))
    return None


def describe(found):
    """Readable report with the writers of the failing instruction's sources."""
    events, _, _ = model(found["name"], 10000)
    code = listing(found["name"])
    n = found["event"]

    def pc_word(event):
        return (event[2], event[3]) if event[0] == "halt" else (event[1], event[2])

    def line(k):
        pc, _ = pc_word(events[k])
        rd = events[k][4] if events[k][0] != "halt" else None
        return f"{k:6d}  {pc:08x}  {code.get(pc, '?'):34s}" + (f"x{rd[0]} = {rd[1]:08x}" if rd else "")

    pc, word = pc_word(events[n])
    if "testbench" in found:
        found["testbench"] += f" at {found['time_ps']/1000:g} ns"
    timed = Path("timeline.txt")
    if timed.exists():              # A replay knows when the instruction retired.
        times = [int(row.split()[0]) for row in timed.read_text().splitlines()]
        if n < len(times):
            found["time_ps"] = times[n]*1000
    elif found["field"] != "testbench check":
        found.pop("time_ps", None)  # Only the time of the later failure is known.
    found.update(pc=f"{pc:08x}", instruction=code.get(pc, "?"))
    lines = [f"program      {found['name']}",
             f"location     pass {found['pass']} (stalls: {STALLS[found['pass']]}) case {found['case']}",
             ("next retiring" if found["field"] == "testbench check" else "instruction") +
             f"  order {n}, PC {pc:08x}, {found['instruction']}",
             f"first wrong  {found['field']}",
             f"  expected   {found['expected']}", f"  actual     {found['actual']}",
             f"cycle        {found['cycle']} after reset"]
    if "testbench" in found and found["field"] != "testbench check":
        lines.append(f"testbench    {found['testbench']}")
    if "time_ps" in found:
        lines.append(f"time         {found['time_ps']/1000:g} ns in this simulation")
    op = decode(word)
    lines.append("source registers and their last writers (reference values)")
    for slot, reg in (sources(op, word) if op not in ("-", "ecall", "ebreak") else []):
        writer = next((k for k in range(n - 1, -1, -1) if events[k][4] and events[k][4][0] == reg), None)
        lines.append(f"  {slot:11s} x{reg:<2d} " + ("never written" if writer is None else
                                                  f"distance {n - writer}: {line(writer).strip()}"))
    lines.append("retirements before it (reference)")
    lines += ["  " + line(k) for k in range(max(0, n - 6), n + 1)]
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    import os
    os.chdir(sys.argv[1])
    mismatch = first(json.loads(Path("cases.json").read_text()))
    if mismatch is None:
        print("No difference from the reference")
        sys.exit(0)
    report = describe(mismatch)
    Path("first_mismatch.txt").write_text(report)
    Path("first_mismatch.json").write_text(json.dumps(mismatch, indent=1))
    print(report, end="")
    sys.exit(1)
