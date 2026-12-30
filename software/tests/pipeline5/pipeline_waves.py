"""Seven waveform programs, checks on their XSim data and the drawings.

prepare                 build the programs
check DIR...            check each program's waves.vcd and draw NAME.png
window DIR NAME TIME    draw the cycles around TIME (ps) of a replay

The drawings come from the VCD that XSim wrote next to the WDB. They are not
screenshots of the XSim window.
"""
import json
import re
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

from locate_mismatch import listing
import rv32im_cases as lab02

STAGES = ["id", "ex", "mem", "wb"]


def programs():
    yield "flow", [f"addi x{i},x0,{i}" for i in range(1, 13)] + ["ebreak"]
    yield "forward", ["addi x1,x0,5", "add x2,x1,x1", "add x3,x2,x1", "sub x4,x3,x1",
                      "add x5,x4,x3", "xor x6,x5,x5", "add x1,x1,x5", "add x1,x1,x1",
                      "add x7,x1,x1", "ebreak"]
    yield "load_use", ["lui x31,0x10", "addi x5,x0,21", "sw x5,0(x31)", "addi x7,x0,3",
                       "lw x1,0(x31)", "add x2,x1,x1", "lw x3,0(x31)", "addi x6,x0,1", "add x4,x3,x6",
                       "sw x4,4(x31)", "ebreak"]
    yield "redirect", ["lui x31,0x10", "addi x1,x0,7", "beq x1,x1,.+12", "sw x1,0(x31)",
                       "div x1,x1,x1", "addi x2,x1,1", "jal x3,.+12", "sw x2,0(x31)",
                       ".word 0xffffffff", "add x4,x3,x2", "ebreak"]
    yield "mdu", ["lui x31,0x10", "addi x5,x0,-100", "addi x6,x0,7", "sw x5,0(x31)",
                  "mul x7,x5,x6", "sw x7,4(x31)", "div x8,x7,x6", "add x9,x8,x7", "ebreak"]
    yield "backpressure", ["lui x31,0x10", "addi x5,x0,85", "sw x5,0(x31)", "lw x6,0(x31)",
                           "sb x6,5(x31)", "addi x7,x6,1", "sw x7,8(x31)", "lw x8,4(x31)", "ebreak"]
    yield "stop", ["lui x31,0x10", "addi x5,x0,9", "sw x5,0(x31)", "div x6,x5,x5",
                   ".word 0xffffffff", "sw x0,0(x31)", "mul x7,x5,x5", "jal x0,.-8"]


PASS = {"backpressure": 2}      # The others run without stalls.


def prepare():
    lab02.directed = lambda: iter(list(programs()))
    lab02.prepare(0, 0, None)


class Waves:
    """Signal values just before every rising clock edge of the last run."""

    def __init__(self, path):
        names, value, self.cycles, self.times = {}, {}, [], []
        clock, now, before = None, 0, {}
        with open(path) as lines:
            for line in lines:
                if line.startswith("$var"):
                    parts = line.split()
                    names.setdefault(parts[3], []).append(parts[4])
                    if parts[4] == "clk":
                        clock = parts[3]
                elif line[0] == "#":
                    # The edge samples what was there before its time step.
                    now, before = int(line[1:]), dict(value)
                elif line[0] in "01xzbXZ" and not line.startswith("$"):
                    bits, code = (line[1:].split() if line[0] == "b" else (line[0], line[1:].strip()))
                    if code == clock and bits == "1":
                        self.cycles.append(before)
                        self.times.append(now)
                    for name in names.get(code, []):
                        value[name] = None if re.search("[xzXZ]", bits) else int(bits, 2)
        # The last program run: the testbench asserts reset again after it.
        end = max(i for i, c in enumerate(self.cycles) if c.get("rst_n")) + 1
        start = max((i for i in range(end) if not self.cycles[i].get("rst_n")), default=-1) + 1
        self.cycles, self.times = self.cycles[start:end], self.times[start:end]

    def at(self, stage, pc):
        """Cycles in which the slot of a stage holds this PC."""
        return [i for i, c in enumerate(self.cycles) if c[stage + "_full"] and c[stage + "_pc"] == pc]

    def when(self, *signals):
        return [i for i, c in enumerate(self.cycles) if all(c[s] for s in signals)]

    def retired(self, pc):
        return next(i for i in self.when("retire_valid") if self.cycles[i]["wb_pc"] == pc)


def need(condition, text):
    if not condition:
        raise SystemExit(f"FAIL: {text}")
    print(f"  ok  {text}")


def check_flow(w):
    for k in range(12):
        where = [w.at(s, 4*k) for s in STAGES]
        if any(len(c) != 1 for c in where) or [c[0] - where[0][0] for c in where] != [0, 1, 2, 3]:
            raise SystemExit(f"FAIL: instruction {k} at {where}")
    print("  ok  every instruction spends one cycle in each of ID, EX, MEM and WB")
    need([w.retired(4*k) - w.retired(0) for k in range(12)] == list(range(12)),
         "12 retirements in 12 consecutive cycles")
    return 0, w.retired(44) + 3


def check_forward(w):
    # {rs2,rs1} matches with the EX/MEM and MEM/WB writers when each PC is in EX.
    wanted = {4: (3, 0), 8: (1, 2), 12: (1, 0), 16: (1, 2), 20: (3, 0), 24: (0, 2), 28: (3, 0),
              32: (3, 3)}
    got = {}
    for pc in wanted:
        cycle, = w.at("ex", pc)
        got[pc] = w.cycles[cycle]["ex_hit_mem"], w.cycles[cycle]["ex_hit_wb"]
    need(got[4] == (3, 0), "distance 1: both operands come from EX/MEM")
    need(got[8] == (1, 2), "distance 1 and 2: rs1 from EX/MEM, rs2 from MEM/WB")
    newest = w.cycles[w.at("ex", 32)[0]]
    need(got[32] == (3, 3) and newest["ex_a"] == newest["ex_b"] == 60,
         "x1 written twice in a row: both stages match and the newer value 60 is used, not 30")
    need(got == wanted, "register matches of all eight dependent instructions")
    need([w.retired(4*k) - w.retired(0) for k in range(9)] == list(range(9)), "no stall cycles")
    return 0, w.retired(32) + 3


def check_load_use(w):
    load, use = 16, 20
    waits = [i for i in w.at("id", use) if w.cycles[i]["id_load_wait"]]
    need(len(waits) == 2, "the dependent add waits 2 cycles in ID")
    cycle, = w.at("ex", use)
    need(w.cycles[cycle]["ex_hit_wb"] == 3 and w.cycles[cycle]["ex_a"] == 21,
         "then takes the load result from MEM/WB")
    need([w.retired(pc) - w.retired(12) for pc in (load, use)] == [2, 4],
         "2 cycles lost: 1 for the load's second MEM cycle, 1 more for the dependence")
    later = [i for i in w.at("id", 32) if w.cycles[i]["id_load_wait"]]
    need(len(later) == 1, "with one independent instruction between, 1 wait cycle")
    return w.at("id", 12)[0] - 1, w.retired(36) + 2


def check_redirect(w):
    need([w.cycles[i]["redirect_pc"] for i in w.when("redirect_valid")] == [20, 36],
         "one redirect for the branch and one for the jump")
    for pc in (12, 16, 28, 32):
        if w.at("ex", pc):
            raise SystemExit(f"FAIL: wrong-path PC {pc:x} reached EX")
    print("  ok  no wrong-path instruction reaches EX")
    need(not w.when("ram_en") and not w.when("mdu_req_valid"), "no wrong-path store or division request")
    need([w.retired(20) - w.retired(8), w.retired(36) - w.retired(24)] == [5, 5],
         "4 empty retirement cycles after each redirect")
    return w.at("id", 4)[0], w.retired(36) + 2


def check_mdu(w):
    start = w.when("mdu_req_valid", "mdu_req_ready")
    done = w.when("mdu_rsp_valid", "mdu_rsp_ready")
    need(len(start) == 2 and len(done) == 2, "exactly one request and one result per M instruction")
    need([d - s for s, d in zip(start, done)] == [3, 19], "result taken on edge 3 (mul) and 19 (div)")
    need([len(w.at("ex", 16)), len(w.at("ex", 24))] == [4, 20], "EX is held for 4 and 20 cycles")
    older = [pc for pc in (12, 20) if any(s < w.retired(pc) < d for s, d in zip(start, done))]
    need(older == [12, 20], "the older stores retire while the MDU is busy")
    need(w.cycles[w.at("ex", 28)[0]]["ex_a"] == 0xffffff9c, "the dependent add receives -100")
    return w.at("id", 12)[0], w.retired(28) + 2


def check_backpressure(w):
    blocked = [i for i, c in enumerate(w.cycles) if c["d_req_valid"] and not c["d_req_ready"]]
    port = ["d_req_valid", "d_addr", "d_wstrb", "d_wdata"]
    need(blocked and all(w.cycles[i][s] == w.cycles[i+1][s] for i in blocked for s in port),
         f"{len(blocked)} blocked request cycles keep address, strobe and data")
    need([(w.cycles[i]["d_addr"], w.cycles[i]["d_wstrb"]) for i in w.when("ram_en")] ==
         [(0x10000, 15), (0x10000, 0), (0x10005, 2), (0x10008, 15), (0x10004, 0)],
         "each of the 5 accesses enables the RAM once, in program order")
    held = [i for i, c in enumerate(w.cycles) if c["wb_full"] and not c["commit_ready"]]
    need(held and all(not w.cycles[i]["retire_valid"] and w.cycles[i]["wb_pc"] == w.cycles[i+1]["wb_pc"]
                      for i in held), f"{len(held)} blocked retirement cycles keep WB unchanged")
    return max(0, w.when("d_req_valid")[0] - 3), w.when("ram_en")[-1] + 2


def check_stop(w):
    cancel, stop, fault = w.when("cancel_ex")[0], w.when("stop")[0], w.when("fault")[0]
    need([stop - cancel, fault - stop] == [1, 1],
         "cancel_ex when the fault is in MEM, stop in WB, recorded one cycle later")
    need(w.cycles[fault]["fault_cause"] == 1, "cause is illegal instruction")
    need(w.retired(12) < stop and max(w.when("retire_valid")) == w.retired(12),
         "the older division retires and is the last retirement")
    need(len(w.when("ram_en")) == 1 and len(w.when("mdu_req_valid")) == 1,
         "the younger store and multiplication send no request")
    return w.at("ex", 12)[-1] - 5, fault + 5


ROWS = {
    "flow": "if_req_pc id ex mem wb retire_valid retire_order rd_data",
    "forward": "id ex ex_hit_mem ex_hit_wb ex_a ex_b ex_result mem wb rd_data",
    "load_use": "id id_load_wait ex ex_hit_wb ex_a ex_b mem d_req_valid ram_en d_rsp_valid d_rdata wb retire_valid",
    "redirect": "if_req_valid if_req_pc redirect_valid redirect_pc id ex mem wb retire_valid ram_en mdu_req_valid",
    "mdu": "id ex mdu_req_valid mdu_req_ready mdu_issued mdu_rsp_valid mdu_rsp_ready mdu_result mem ram_en wb retire_valid",
    "backpressure": "ex mem d_req_valid d_req_ready d_addr d_wstrb d_wdata ram_en d_rsp_valid d_rsp_ready d_rdata wb commit_ready retire_valid",
    "stop": "id ex mdu_req_valid mdu_rsp_valid mem cancel_ex wb retire_valid stop fault fault_cause ram_en",
    "window": "id id_load_wait ex ex_hit_mem ex_hit_wb ex_saved ex_a ex_b ex_result mdu_req_valid mdu_rsp_valid mem d_req_valid d_req_ready d_addr d_wdata ram_en wb commit_ready retire_valid rd rd_data stop",
}
BITS = set("retire_valid id_load_wait d_req_valid d_req_ready ram_en d_rsp_valid d_rsp_ready if_req_valid "
           "redirect_valid mdu_req_valid mdu_req_ready mdu_issued mdu_rsp_valid mdu_rsp_ready cancel_ex stop "
           "fault commit_ready".split())
VALID = {"redirect_pc": "redirect_valid", "retire_order": "retire_valid", "rd_data": "rd_we", "rd": "rd_we",
         "d_addr": "d_req_valid", "d_wdata": "d_req_valid", "d_wstrb": "d_req_valid",
         "mdu_result": "mdu_rsp_valid", "d_rdata": "d_rsp_valid", "if_req_pc": "if_req_valid",
         "ex_a": "ex_full", "ex_b": "ex_full", "ex_result": "ex_full", "ex_hit_mem": "ex_full",
         "ex_hit_wb": "ex_full", "ex_saved": "ex_full", "fault_cause": "fault"}


def draw(w, kind, name, first, last, title, path, mark=None):
    code = listing(name)
    first, last = max(0, first), min(last, len(w.cycles) - 1)
    rows = ROWS[kind].split()
    width = max(12, .62*(last - first + 1) + 2)
    figure, axes = plt.subplots(figsize=(width, .42*(len(rows) + 2) + .6))
    colors = plt.get_cmap("tab20").colors
    span = range(first, last + 1)
    for c in span:
        axes.axvline(c, color="0.9", lw=.6, zorder=0)
        axes.plot([c, c, c+.5, c+.5, c+1], [.1, .7, .7, .1, .1], color="0.45", lw=.9)
    for r, row in enumerate(rows, 1):
        y = -r
        if row in BITS:
            xs, ys = [], []
            for c in span:
                level = w.cycles[c][row]
                xs += [c, c+1]
                ys += [y + .1 + .6*(level or 0)]*2
                if level:
                    axes.fill_between([c, c+1], y + .1, y + .7, color="#cfe3f5", lw=0)
            axes.plot(xs, ys, color="#1f4e79", lw=1.2)
            continue
        # Join equal neighbours into one box.
        start, previous = first, None
        for c in [*span, None]:
            value = None
            if c is not None:
                now = w.cycles[c]
                if row in STAGES:
                    value = now[row + "_pc"] if now[row + "_full"] else None
                elif now.get(VALID.get(row, "rst_n")):
                    value = now[row] if now[row] is not None else "x"
            if c is None or value != previous:
                if previous is not None:
                    end = last + 1 if c is None else c
                    stage = row in STAGES
                    color = colors[2*(previous//4 % 10) + 1] if stage else "#f3f3f3"
                    axes.fill_between([start, end], y + .08, y + .78, facecolor=color, edgecolor="0.4", lw=.7)
                    if stage:
                        text = code.get(previous, f"{previous:x}")
                        text = text.replace(" ", "\n", 1) if end - start < 3 else text
                        size = 6
                    else:
                        text = previous if isinstance(previous, str) else f"{previous:x}"
                        size = 6 if len(text) > 5 and end - start == 1 else 7.5
                    axes.text((start + end)/2, y + .43, text, ha="center", va="center", fontsize=size,
                              linespacing=.9, clip_on=True)
                start, previous = c, value
    if mark is not None:
        axes.axvspan(mark, mark + 1, color="#d62728", alpha=.18, lw=0)
        axes.text(mark + .5, 1.0, "first mismatch", color="#d62728", ha="center", fontsize=8)
    axes.set_yticks([.4] + [.4 - r for r in range(1, len(rows) + 1)])
    axes.set_yticklabels(["clk"] + [f"{r.upper()} slot" if r in STAGES else r for r in rows], fontsize=8)
    axes.set_xticks([c + .5 for c in span])
    axes.set_xticklabels([str(c) for c in span], fontsize=7)
    axes.set_xlim(first, last + 1)
    axes.set_ylim(-len(rows) - .1, 1.3)
    axes.set_xlabel("cycle after reset (values as sampled by the edge at the end of the cycle)", fontsize=8)
    axes.set_title(title, fontsize=10, loc="left")
    axes.tick_params(length=0)
    for side in axes.spines.values():
        side.set_visible(False)
    figure.tight_layout()
    figure.savefig(path, dpi=110)
    plt.close(figure)


def check(folders):
    names = [name for name, _ in programs()]
    for folder in map(Path, folders):
        name = folder.name
        if name not in names:
            raise SystemExit(f"Unknown program {name}")
        print(name)
        import os
        here = Path.cwd()
        os.chdir(folder)
        w = Waves("waves.vcd")
        first, last = globals()["check_" + name](w)
        stalls = "with long stalls" if PASS.get(name) else "no stalls"
        draw(w, name, name, first, last, f"{name}: XSim 2024.1.1, {stalls}, values in hex", f"{name}.png")
        os.chdir(here)
    print(f"PASS: {len(folders)} waveforms")


def window(folder, name, time):
    import os
    os.chdir(folder)
    w = Waves("waves.vcd")
    # A testbench message may be printed between two edges.
    mark = max((i for i, t in enumerate(w.times) if t <= int(time)), default=0)
    draw(w, "window", name, mark - 14, mark + 4, f"{name}: cycles before the first mismatch, XSim replay, values in hex",
         "first_mismatch.png", mark)
    print(f"Drawing: {Path.cwd()/'first_mismatch.png'}")


if __name__ == "__main__":
    if sys.argv[1] == "prepare":
        prepare()
    elif sys.argv[1] == "check":
        check(sys.argv[2:])
    else:
        window(*sys.argv[2:])
