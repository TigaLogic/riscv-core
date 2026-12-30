"""Validate the target's report against the two 2K vectors and independent RTL counters."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

CRC = {"performance": (0xe9f5, 0xe714, 0x1fd7, 0x8e3a),
       "validation": (0x18f2, 0xe3c1, 0x0747, 0x8d84)}
SIGNALS = ("mdu", "memory", "load_use", "redirect")
SHORT = "ERROR! Must execute for at least 10 secs for a valid result!"
VALID = "Correct operation validated. See README.md for run and reporting rules."


def check(text, kind, mode, hz, count):
    def require(ok, reason):
        if not ok:
            raise ValueError(f"{kind}: {reason}")

    def field(name):
        rows = re.findall(r"^" + re.escape(name) + r"\s*:\s*(.+)$", text, re.M)
        require(len(rows) == 1, name)
        return rows[0]

    require(text.startswith(f"2K {kind} run parameters for coremark.\n"), "seed set")
    require(int(field("CoreMark Size")) == 666 and int(field("Iterations")) == count,
            "data size or iteration count")
    crc = [int(field(key), 16) for key in
           ("seedcrc", "[0]crclist", "[0]crcmatrix", "[0]crcstate", "[0]crcfinal")]
    require(tuple(crc[:4]) == CRC[kind], "seed or kernel CRC mismatch")
    require(0 <= crc[4] <= 65535, "invalid final CRC")
    row = re.findall(r"^RTL cycles=(\d+) retired=(\d+) mul=(\d+) div=(\d+)" +
                     r" (\d+)" * 9 + "$", text, re.M)
    require(len(row) == 1, "missing RTL counters or invalid stop")
    cycles, retired, mul, div, *extra = map(int, row[0])
    require(cycles == int(field("Total ticks")) and retired > 0 and
            sum(extra[4:]) + retired == cycles, "inconsistent cycle accounting")
    require(all(x <= cycles for x in extra[:4]) and mul + div <= retired, "event counts")
    seconds = cycles / hz
    require(abs(float(field("Total time (secs)")) - seconds) <= 0.000001,
            "target time differs from RTL")
    require(abs(float(field("Iterations/Sec")) - count / seconds) <= 0.000001,
            "target rate differs from RTL")
    errors = [line for line in text.splitlines() if "ERROR" in line or "Errors detected" in line]
    if cycles < 10 * hz:
        require(mode == "debug", "less than 10 seconds")
        require(errors == [SHORT, "Errors detected"] and VALID not in text,
                "unexpected failure in Debug Run")
    else:
        require(not errors and text.count(VALID) == 1, "target validation failed")
        if kind == "performance":
            expected = (field("Iterations/Sec") + " / " + field("Compiler version") + " " +
                        field("Compiler flags") + " / " + field("Memory location"))
            require(field("CoreMark 1.0") == expected, "invalid score line")
    result = dict(iterations=count, hz=hz, cycles=cycles, retired=retired,
                  cpi=cycles / retired, ipc=retired / cycles, seconds=seconds,
                  mul=mul, div=div, crc=[f"{x:04x}" for x in crc],
                  events=dict(zip(SIGNALS, extra[:4])),
                  nonretiring=dict(zip((*SIGNALS, "other"), extra[4:])))
    if mode == "full" and kind == "performance":
        result.update(iterations_per_sec=count / seconds, per_mhz=count * 1e6 / cycles)
    return result


def compare_final_crc(directory, count, results):
    # crcfinal depends on the iteration count. Obtain it independently from
    # the native POSIX port. Its wall time and throughput are never scored.
    here = Path(__file__).resolve().parent
    root = here.parents[1]
    src = Path(os.environ.get("COREMARK_DIR", root / "build/coremark/upstream")).resolve()
    subprocess.run(["sha256sum", "--quiet", "-c", here / "posix.sha256"], cwd=src, check=True)
    oracle = directory.resolve() / "oracle"
    subprocess.run(["gcc", "-O2", "-DMEM_METHOD=MEM_STATIC", '-DFLAGS_STR="-O2"',
                    "-I.", "-Iposix", "core_main.c", "core_list_join.c", "core_matrix.c",
                    "core_state.c", "core_util.c", "posix/core_portme.c", "-o", oracle],
                   cwd=src, check=True)
    for kind, seed in (("performance", "0"), ("validation", "13333")):
        log = subprocess.check_output([oracle, seed, seed, "102", str(count), "7", "1", "2000"],
                                      text=True)
        values = re.findall(r"^(?:seedcrc|\[0\]crc(?:list|matrix|state|final))\s*: 0x([a-f0-9]+)$",
                            log, re.M)
        if values != results[kind]["crc"]:
            raise ValueError(f"{kind}: native CRC mismatch {values}")
        print(directory.name, kind, "native reference CRCs", *values)


def main(directory, mode, hz, count):
    if mode not in ("full", "debug") or hz <= 0 or count <= 0:
        raise ValueError("invalid parameters")
    results = {name: check((directory / (name + ".txt")).read_text(), name, mode, hz, count)
               for name in CRC}
    compare_final_crc(directory, count, results)
    label = "Debug Run" if mode == "debug" else "RTL simulation"
    (directory / "result.json").write_text(json.dumps(
        dict(config=directory.name, mode=label, **results), indent=2) + "\n")
    print(label, directory.name, "both seed sets and RTL counters checked")


if __name__ == "__main__":
    main(Path(sys.argv[1]), sys.argv[2], int(sys.argv[3]), int(sys.argv[4]))
