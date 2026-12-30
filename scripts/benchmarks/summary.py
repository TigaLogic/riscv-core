"""Cross-check equal workloads and print a compact comparison."""
import json
import re
import sys
from pathlib import Path


def summarize(out, configs):
    rows = []
    workloads = {}
    divisions = {}
    for cfg in configs:
        data = json.loads((out / cfg / "result.json").read_text())
        for kind in ("performance", "validation"):
            r = data[kind]
            workload = (kind, r["iterations"])
            signature = (r["retired"], r["mul"], r["div"], r["crc"])
            if workloads.setdefault(workload, signature) != signature:
                raise ValueError(f"{cfg}: inconsistent retirement counts or CRCs")
        line = (out / "division" / (cfg + ".txt")).read_text()
        ticks = int(re.match(r"RTL cycles=(\d+) retired=641 mul=0 div=256 ", line)[1])
        divisions[cfg] = ticks
        p = data["performance"]
        rows.append([cfg, p["iterations"], p["cycles"], p["retired"],
                     f'{p["cpi"]:.5f}', f'{p["ipc"]:.5f}', ticks,
                     f'{p["iterations_per_sec"]:.6f}' if "iterations_per_sec" in p else "-",
                     f'{p["per_mhz"]:.6f}' if "per_mhz" in p else "-"])
    if "pipeline5-1" in divisions and "pipeline5-4" in divisions:
        for step in (2, 4):
            saved = divisions["pipeline5-1"] - divisions[f"pipeline5-{step}"]
            if saved != (32 - 32 // step) * 256:
                raise ValueError(f"Unexpected divider latency delta for {step} steps")
    header = "config iterations cycles retired CPI IPC division_cycles iter/s iter/s/MHz"
    text = "\t".join(header.split()) + "\n"
    text += "".join("\t".join(map(str, row)) + "\n" for row in rows)
    (out / "summary.tsv").write_text(text)
    print(data["mode"])
    print(text, end="")


if __name__ == "__main__":
    summarize(Path(sys.argv[1]), sys.argv[2:])
