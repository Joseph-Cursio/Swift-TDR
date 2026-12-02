"""Tables for ../results/crash-rerun.md from run.sh's reports.

python3 -I summarize.py OUT [-x LABEL.i ...] [LABEL ...]

OUT holds LABEL.i.json and runs.tsv. Per run: EX-9's reruns from E94's timing block (times and
seconds per arm), the arm's own test time (its full-run channels), head build+test, the cells of
the planted test and the other rows' cells per arm, CR1 and the header's warnings. Then medians and
nearest-rank p90 per label. `-x LABEL.i` keeps run i of LABEL in the per-run tables but leaves it out
of the medians (a run that overlapped other work). R00's own test time is the same tests without
the crash: the arm's ordinary test time.
"""

import collections
import json
import math
import os
import sys


def nearest_rank(values, q):
    ordered = sorted(values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)]


def median(values):
    ordered = sorted(values)
    n = len(ordered)
    return ordered[n // 2] if n % 2 else (ordered[n // 2 - 1] + ordered[n // 2]) / 2


def channel_seconds(entries):
    return sum(e["seconds"] for e in entries)


def planted(row):
    name = row["id"]["name"]
    return name in ("revidCrashProbe()", "traps()") and (
        row["id"]["suite_path"] in ([], ["AAACrashProbeTests"])
    )


def cell_label(cell):
    label = cell["outcome"]["kind"]
    if "full_run" in cell:
        label += " (full run: %s)" % cell["full_run"]["outcome"]["kind"]
    return label


def read(out, label, index):
    with open(os.path.join(out, "%s.%d.json" % (label, index))) as handle:
        doc = json.load(handle)
    timing = doc["timing"]
    arms = {a["arm"]: a for a in timing["arms"]}
    row = next(r for r in doc["rows"] if planted(r))
    others = collections.defaultdict(collections.Counter)
    for r in doc["rows"]:
        if r is row:
            continue
        for arm, cell in r["cells"].items():
            others[arm][cell["outcome"]["kind"]] += 1
    cr1 = [f for f in doc["run_findings"] if f["rule"] == "CR1"]
    return {
        "doc": doc,
        "arms": arms,
        "hbt": timing["head_build_test_seconds"],
        "total": timing["total_seconds"],
        "multiplier": timing.get("multiplier"),
        "planted": {arm: cell_label(cell) for arm, cell in row["cells"].items()},
        "primary": row["verdict"]["primary"],
        "others": others,
        "cr1": [f.get("evidence", "") for f in cr1],
        "warnings": doc["header"]["warnings"],
        "levels": doc["headline"].get("level_counts", []),
    }


def main():
    out = sys.argv[1]
    runs = collections.defaultdict(dict)
    with open(os.path.join(out, "runs.tsv")) as handle:
        for line in handle:
            f = line.rstrip("\n").split("\t")
            runs[f[0]][int(f[1])] = {"exit": int(f[2]), "wall": float(f[3]), "load": (f[4], f[5])}
    args, excluded = sys.argv[2:], set()
    while "-x" in args:
        at = args.index("-x")
        excluded.add(args[at + 1])
        del args[at:at + 2]
    labels = args or sorted(runs)

    print("### Per run\n")
    print("| Variant | Run | Exit | Wall (s) | Load 1-min before→after | Arm | Own tests (s) | Selection tests (s) "
          "| Reruns (n) | Reruns (s) | Repeats (n, s) | Reruns ÷ own tests (cut short) | Reruns ÷ head B+T | Head B+T (s) "
          "| Total (s) | Multiplier |")
    print("|" + "---|" * 16)
    stats = collections.defaultdict(lambda: collections.defaultdict(list))
    details = []
    for label in labels:
        for index in sorted(runs[label]):
            meta = runs[label][index]
            r = read(out, label, index)
            details.append((label, index, r))
            counted = "%s.%d" % (label, index) not in excluded
            base_own = channel_seconds(r["arms"]["R00"]["tests"])
            for arm in ("R01", "R11"):
                a = r["arms"][arm]
                own = channel_seconds(a["tests"])
                sel = channel_seconds(a["selection_tests"])
                rn, rs = a["reruns"]["times"], a["reruns"]["seconds"]
                ratio_own = rs / own if own else float("nan")
                ratio_hbt = rs / r["hbt"] if r["hbt"] else float("nan")
                print("| %s | %d | %d | %.1f | %s→%s | %s | %.2f | %.2f | %d | %.1f | %d, %.1f | %.1f | %.2f | %.1f | %.1f | %s |" % (
                    label, index, meta["exit"], meta["wall"], meta["load"][0], meta["load"][1], arm, own, sel,
                    rn, rs, a["repeats"]["times"], a["repeats"]["seconds"], ratio_own, ratio_hbt, r["hbt"],
                    r["total"], r["multiplier"]))
                if not counted:
                    continue
                s = stats[(label, arm)]
                s["base_own"].append(base_own)
                s["ratio_base"].append(rs / base_own if base_own else float("nan"))
                s["own"].append(own)
                s["reruns_n"].append(rn)
                s["reruns_s"].append(rs)
                if rn:
                    s["per_rerun"].append(rs / rn)
                s["ratio_own"].append(ratio_own)
                s["ratio_hbt"].append(ratio_hbt)
            if not counted:
                continue
            s = stats[(label, "run")]
            s["hbt"].append(r["hbt"])
            s["total"].append(r["total"])
            s["wall"].append(meta["wall"])
            s["multiplier"].append(r["multiplier"])
            s["reruns_share"].append(sum(a["reruns"]["seconds"] for a in r["arms"].values()) / r["total"])

    print("\n### Medians and p90 (nearest rank) per variant\n")
    if excluded:
        print("Left out of the medians: %s.\n" % ", ".join(sorted(excluded)))
    print("| Variant | Arm | n | Reruns (n) | Reruns (s) | s per rerun | Own tests (s) | Reruns ÷ own tests (cut short) "
          "| R00 whole Swift Testing run, no crash (s) | Reruns ÷ R00 whole run | Reruns ÷ head B+T |")
    print("|---|---|---|---|---|---|---|---|---|---|---|")
    fmt = lambda xs: "%.2f / %.2f" % (median(xs), nearest_rank(xs, 0.9)) if xs else "–"
    for label in labels:
        for arm in ("R01", "R11"):
            s = stats[(label, arm)]
            print("| %s | %s | %d | %s | %s | %s | %s | %s | %s | %s | %s |" % (
                label, arm, len(s["own"]), fmt(s["reruns_n"]), fmt(s["reruns_s"]), fmt(s["per_rerun"]),
                fmt(s["own"]), fmt(s["ratio_own"]), fmt(s["base_own"]), fmt(s["ratio_base"]), fmt(s["ratio_hbt"])))
    print("\n| Variant | n | Head B+T (s) | Total (s) | Wall (s) | Multiplier (total ÷ head B+T) | Reruns' share of total |")
    print("|---|---|---|---|---|---|---|")
    for label in labels:
        s = stats[(label, "run")]
        print("| %s | %d | %s | %s | %s | %s | %s |" % (
            label, len(s["hbt"]), fmt(s["hbt"]), fmt(s["total"]), fmt(s["wall"]), fmt(s["multiplier"]),
            fmt(s["reruns_share"])))

    print("\n### Cells\n")
    print("| Variant | Run | Planted test R00 / R01 / R10 / R11 | Primary | Other rows R11 | Other rows R01 | CR1 | Warnings |")
    print("|---|---|---|---|---|---|---|---|")
    for label, index, r in details:
        p = r["planted"]
        cells = " / ".join(p.get(arm, "?") for arm in ("R00", "R01", "R10", "R11"))
        other = lambda arm: ", ".join("%s %d" % (k, v) for k, v in sorted(r["others"][arm].items()))
        print("| %s | %d | %s | %s | %s | %s | %s | %s |" % (
            label, index, cells, r["primary"], other("R11"), other("R01"),
            "; ".join(r["cr1"]) or "none", "; ".join(r["warnings"]) or "none"))


if __name__ == "__main__":
    main()
