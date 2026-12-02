"""SW-20 shrink probe: runs each named property test alone, n times, and summarises.

Usage: python3 -I measure.py WORK OUT RUNS CAP TEST...

WORK is the built copy of the package; raw consoles and event streams go to WORK/raw. OUT gets
runs.tsv (one row per run) and summary.txt (per test: n, median, p90 by nearest rank). A run still
going after CAP seconds is stopped (its whole process group) and recorded as capped. Every
`swift test` here fails by design. Runs are serial; each records the one-minute load average before
and after.
"""

import json
import math
import os
import re
import signal
import subprocess
import sys
import time

PROBE = re.compile(r"SHRINKPROBE name=(\S+) calls=(\d+) failing_calls=(\d+) "
                   r"first_failure_call=(\S+) first_failure_s=(\S+) total_s=(\S+)")
SHRUNK = re.compile(r"after (\d+) iterations?\)")


def nearest_rank(values, q):
    ordered = sorted(values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)]


def median(values):
    ordered = sorted(values)
    middle = len(ordered) // 2
    return ordered[middle] if len(ordered) % 2 else (ordered[middle - 1] + ordered[middle]) / 2


def max_silence(stream_path):
    """The longest gap between consecutive event instants in a 6.4 event stream (seconds)."""
    instants = []
    try:
        with open(stream_path) as stream:
            for line in stream:
                instant = json.loads(line).get("payload", {}).get("instant")
                if instant:
                    instants.append(instant["absolute"])
    except FileNotFoundError:
        return None
    gaps = [b - a for a, b in zip(instants, instants[1:])]
    return max(gaps) if gaps else 0.0


def run_once(work, raw, test, index, cap):
    stem = os.path.join(raw, f"{test}-{index}")
    for suffix in (".jsonl", ".console.txt"):
        if os.path.exists(stem + suffix):
            os.remove(stem + suffix)
    command = ["swift", "test", "--skip-build", "--build-system", "swiftbuild", "--disable-xctest",
               "--filter", rf"\.{test}\(", "--event-stream-version", "6.4",
               "--event-stream-output-path", stem + ".jsonl"]
    load_before = os.getloadavg()[0]
    start = time.monotonic()
    with open(stem + ".console.txt", "w") as console:
        process = subprocess.Popen(command, cwd=work, stdout=console, stderr=subprocess.STDOUT,
                                   start_new_session=True)
        capped = False
        try:
            process.wait(timeout=cap)
        except subprocess.TimeoutExpired:
            capped = True
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
    wall = time.monotonic() - start
    load_after = os.getloadavg()[0]
    with open(stem + ".console.txt", errors="replace") as console:
        text = console.read()
    row = {"test": test, "run": index, "capped": capped, "exit": process.returncode,
           "wall_s": wall, "load1_before": load_before, "load1_after": load_after,
           "calls": None, "failing_calls": None, "first_failure_call": None,
           "first_failure_s": None, "test_s": None, "steps_reported": None,
           "max_silence_s": max_silence(stem + ".jsonl")}
    probe = PROBE.search(text)
    if probe:
        row["calls"] = int(probe.group(2))
        row["failing_calls"] = int(probe.group(3))
        first = probe.group(4)
        row["first_failure_call"] = None if first == "none" else int(first)
        row["first_failure_s"] = None if probe.group(5) == "none" else float(probe.group(5))
        row["test_s"] = float(probe.group(6))
    shrunk = SHRUNK.search(text)
    if shrunk:
        row["steps_reported"] = int(shrunk.group(1))
    elif row["failing_calls"]:
        row["steps_reported"] = 0
    return row


def derived(row):
    """Shrink-phase calls (candidates tried) and accepted steps, from the meter's counts."""
    if not row["first_failure_call"]:
        return None, None
    # Calls after the first failure, less the final run that records the shrunk input's issues.
    candidates = row["calls"] - row["first_failure_call"] - 1
    accepted = row["failing_calls"] - 2
    return candidates, accepted


COLUMNS = ["test", "run", "capped", "exit", "wall_s", "test_s", "first_failure_call",
           "first_failure_s", "calls", "shrink_candidates", "steps", "steps_reported",
           "max_silence_s", "load1_before", "load1_after"]


def cell(value):
    if value is None:
        return "-"
    if isinstance(value, float):
        return f"{value:.3f}"
    return str(value)


def stats(values, unit="", digits=2):
    values = [v for v in values if v is not None]
    if not values:
        return "n=0"
    fmt = f"{{:.{digits}f}}"
    if len(values) == 1:
        return f"n=1 {fmt.format(values[0])}{unit} (single)"
    return (f"n={len(values)} median {fmt.format(median(values))}{unit}"
            f" p90 {fmt.format(nearest_rank(values, 0.9))}{unit}"
            f" range {fmt.format(min(values))}-{fmt.format(max(values))}{unit}")


def summarise(rows, out):
    with open(os.path.join(out, "summary.txt"), "w") as summary:
        summary.write("SW-20 shrink probe: per test, runs alone, serial. p90 by nearest rank.\n")
        summary.write("candidates = body calls after the first failing trial, less the final "
                      "recording run; steps = accepted shrinks.\n\n")
        for test in dict.fromkeys(r["test"] for r in rows):
            mine = [r for r in rows if r["test"] == test]
            failed = [r for r in mine if r["first_failure_call"]]
            capped = [r for r in mine if r["capped"]]
            summary.write(f"{test}: runs {len(mine)}, failure found {len(failed)}, capped {len(capped)}\n")
            summary.write(f"  first failing trial     {stats([r['first_failure_call'] for r in failed], '', 0)}\n")
            summary.write(f"  time to first failure   {stats([r['first_failure_s'] for r in failed], ' s', 3)}\n")
            summary.write(f"  test time incl. shrink  {stats([r['test_s'] for r in failed], ' s', 3)}\n")
            summary.write(f"  swift test wall         {stats([r['wall_s'] for r in mine], ' s')}\n")
            summary.write(f"  shrink candidates       {stats([r['shrink_candidates'] for r in failed], '', 0)}\n")
            summary.write(f"  accepted steps          {stats([r['steps'] for r in failed], '', 0)}\n")
            summary.write(f"  steps (library message) {stats([r['steps_reported'] for r in failed], '', 0)}\n")
            summary.write(f"  longest event silence   {stats([r['max_silence_s'] for r in mine], ' s', 3)}\n")
            per_call = [r["test_s"] / r["calls"] for r in failed if r["calls"]]
            summary.write(f"  test time per body call {stats([p * 1000 for p in per_call], ' ms', 3)}\n")
            summary.write(f"  load1 before/after      {stats([r['load1_before'] for r in mine])} / "
                          f"{stats([r['load1_after'] for r in mine])}\n\n")


def main():
    work, out, runs, cap = sys.argv[1], sys.argv[2], int(sys.argv[3]), float(sys.argv[4])
    tests = sys.argv[5:]
    raw = os.path.join(work, "raw")
    os.makedirs(raw, exist_ok=True)
    os.makedirs(out, exist_ok=True)
    tsv_path = os.path.join(out, "runs.tsv")
    rows = []
    if os.path.exists(tsv_path):  # append to an earlier invocation's rows (other tests)
        with open(tsv_path) as tsv:
            header = tsv.readline().rstrip("\n").split("\t")
            for line in tsv:
                values = dict(zip(header, line.rstrip("\n").split("\t")))
                if values["test"] in tests:
                    continue
                rows.append(parse_row(values))
    for test in tests:
        for index in range(1, runs + 1):
            row = run_once(work, raw, test, index, cap)
            row["shrink_candidates"], row["steps"] = derived(row)
            rows.append(row)
            print(f"{test} #{index}: wall {row['wall_s']:.1f} s, calls {row['calls']}, "
                  f"steps {row['steps']}, capped {row['capped']}, load {row['load1_before']:.2f}"
                  f"->{row['load1_after']:.2f}", flush=True)
    with open(tsv_path, "w") as tsv:
        tsv.write("\t".join(COLUMNS) + "\n")
        for row in rows:
            tsv.write("\t".join(cell(row.get(c)) for c in COLUMNS) + "\n")
    summarise(rows, out)


def parse_row(values):
    def number(key, kind):
        value = values.get(key, "-")
        return None if value == "-" else kind(value)
    return {"test": values["test"], "run": int(values["run"]), "capped": values["capped"] == "True",
            "exit": number("exit", int), "wall_s": number("wall_s", float),
            "test_s": number("test_s", float), "first_failure_call": number("first_failure_call", int),
            "first_failure_s": number("first_failure_s", float), "calls": number("calls", int),
            "shrink_candidates": number("shrink_candidates", int), "steps": number("steps", int),
            "steps_reported": number("steps_reported", int),
            "max_silence_s": number("max_silence_s", float),
            "load1_before": number("load1_before", float), "load1_after": number("load1_after", float),
            "failing_calls": None}


if __name__ == "__main__":
    main()
