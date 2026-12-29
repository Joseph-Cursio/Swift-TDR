"""Prints median (lowest-highest) seconds per step of vm-cost.sh's TSV files. Usage: python3 -I summarize.py results/*.tsv"""
import statistics
import sys

for path in sys.argv[1:]:
    runs = {}
    with open(path) as lines:
        for line in lines:
            round_, machine, step, value, status, _ = line.rstrip("\n").split("\t")
            assert status == "0", line
            runs.setdefault((round_, machine), {})[step] = float(value)
    vms = [run for (_, machine), run in runs.items() if machine != "mac"]
    rows = {
        "clone, boot, stop, delete": [run["clone"] + run["boot"] + run["stop"] + run["delete"] for run in vms],
        "boot": [run["boot"] for run in vms],
        "first job": [run["job1"] for run in vms],
        "second job": [run["job2"] for run in vms],
        "first job minus second": [run["job1"] - run["job2"] for run in vms],
        "clone, boot, stop, delete, and first job minus second": [
            run["clone"] + run["boot"] + run["stop"] + run["delete"] + run["job1"] - run["job2"] for run in vms
        ],
        "disk MiB": [run["disk-MiB"] for run in vms],
        "both jobs on the Mac": [run[job] for (_, m), run in runs.items() if m == "mac" for job in ("job1", "job2")],
    }
    print(path)
    for name, values in rows.items():
        if values:
            print(f"  {name}: {statistics.median(values):.1f} ({min(values):.1f}-{max(values):.1f}), n = {len(values)}")
