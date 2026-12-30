"""Recheck the archived comparison and, optionally, the migrated worktree."""
import argparse
import csv
import hashlib
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def rows(path):
    with (HERE / path).open(encoding="utf-8", newline="") as stream:
        return list(csv.DictReader(stream, delimiter="\t", quoting=csv.QUOTE_NONE))


def compare(filename, fields=None):
    def records(phase):
        data = rows(Path(phase) / filename)
        if not data:
            raise SystemExit(f"Empty evidence: {phase}/{filename}")
        return Counter(tuple(row[k] for k in (fields or row)) for row in data)

    before = records("baseline")
    after = records("post_migration")
    if before != after:
        for label, differences in [("baseline", before - after), ("post_migration", after - before)]:
            for item, count in list(differences.items())[:10]:
                print(label, count, *item)
        raise SystemExit(f"Difference in {filename}")
    print(filename, sum(before.values()), "matching rows")


def verify_files():
    files = rows("files.tsv")
    if len(files) != 1208 or any(len({row[k] for row in files}) != len(files)
                                 for k in ("before", "after")):
        raise SystemExit("Incomplete or ambiguous mapping")
    for row in files:
        path = ROOT / row["after"]
        if "__pycache__" in path.parts:
            # An ignored local cache was present at audit time.
            continue
        if hashlib.sha256(path.read_bytes()).hexdigest() != row["after_sha256"]:
            raise SystemExit(f"Worktree has changed: {path}")
        if path.suffix in (".sv", ".svh", ".xdc") or path.name == "task_plan.md":
            if row["before_sha256"] != row["after_sha256"]:
                raise SystemExit(f"Unexpected migration edit: {path}")
    print(len(files), "paths accounted for, ignored Python cache excluded from content check")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--worktree", action="store_true", help="also check the migration snapshot")
    options = parser.parse_args()
    if options.worktree:
        verify_files()
    compare("commands.tsv", ["job", "exit"])
    failures = {row["job"]: row["exit"] for row in rows("baseline/commands.tsv")
                if row["exit"] != "0"}
    print("Nonzero exit codes in both runs", failures)
    for filename in ("checks.tsv", "artifacts.tsv", "waves.tsv", "vcd.tsv", "synthesis.tsv"):
        compare(filename)
    compare("warnings.tsv", ["job", "code", "count"])
    # Separate builds can have different bitstream headers.
    streams = rows("bitstreams.tsv")
    for core in ("single_cycle", "multi_cycle", "pipeline5"):
        pair = [s for s in streams if s["core"] == core]
        if (len(pair) != 2 or {s["phase"] for s in pair} != {"baseline", "post_migration"}
                or len({(s["payload_bytes"], s["payload_sha256"]) for s in pair}) != 1):
            raise SystemExit(f"Inconsistent bitstream evidence: {core}")
        print(core, "matching configuration payload")
    compare("fpga.tsv", ["target", "LUT", "FF", "DSP", "BRAM_tile",
                         "WNS_ns", "TNS_ns", "WHS_ns", "THS_ns"])
