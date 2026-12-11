"""One line per revid run in pbt-vm.sh's (and pbt-revid-vm.sh's) results (#18, SW-20).

python3 -I summarize.py OUT [OUT...]

OUT is a stage's out/ directory. A slug whose revid.json is empty (the run was stopped) is taken from a later
OUT that has it, with that OUT's wall.txt; the mutant comes from the first OUT's packages.tsv. Columns:
slug, mutant (name, operator, file:line), kind (`crash` when a red property was still running when its
property run ended, so the process died; else `failure`), red property names, revid's exit and wall
seconds, the property rows' R00 cells other than PASS, every row's R00 cells other than PASS (counts by
kind; TIMEOUT and UNATTRIBUTED are SW-20's readings), TIMEOUT cells in any arm, rows, run-level findings,
R00's reruns and repeats (times and seconds), and from the arm streams the longest silence and the
longest property test (gaps.py).
"""

import collections
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gaps  # noqa: E402
import reds  # noqa: E402


def tsv(path):
    if not os.path.exists(path):
        return []
    return [line.rstrip("\n").split("\t") for line in open(path) if line.strip() and not line.startswith("#")]


def counts(counter):
    return ", ".join("%s %d" % (k, v) for k, v in sorted(counter.items())) or "-"


def streams(root, props):
    worst_gap, worst_prop = (0.0, ""), (0.0, "")
    base = os.path.join(root, "revid-streams")
    if not os.path.isdir(base):
        return None
    for arm in sorted(os.listdir(base)):
        runs = os.path.join(base, arm, "runs")
        for run in sorted(os.listdir(runs)):
            path = os.path.join(runs, run, "events.jsonl")
            if not os.path.exists(path):
                continue
            stream = sorted(gaps.events(path), key=lambda e: e[0])
            for a, b in zip(stream, stream[1:]):
                worst_gap = max(worst_gap, (b[0] - a[0], "%s/%s" % (arm, run)))
            started, starts = {}, [instant for instant, kind, _ in stream if kind == "runStarted"]
            for instant, kind, test in stream:
                name = gaps.key(test)
                if name is None:
                    continue
                if kind == "testStarted":
                    started[test] = instant
                elif kind in ("testEnded", "testSkipped") and test in started and name in props:
                    worst_prop = max(worst_prop, (instant - started.pop(test), name[0]))
            for test, instant in started.items():
                if gaps.key(test) in props:
                    end, bounded = reds.cut_off(instant, starts, stream[-1][0])
                    mark = " (unended)" if bounded else " (unended, last run)"
                    worst_prop = max(worst_prop, (end - instant, gaps.function(test) + mark))
    return worst_gap, worst_prop


def main():
    outs = sys.argv[1:]
    print("\t".join(["# slug", "mutant", "kind", "red names", "revid", "property R00 not PASS", "all R00 not PASS",
                     "TIMEOUT any arm", "rows", "findings", "R00 reruns", "R00 repeats", "longest silence s",
                     "longest property s"]))
    for package in tsv(os.path.join(outs[0], "packages.tsv")):
        slug = package[0]
        if package[1] != "built" or len(package) < 11 or package[10] == "none":
            continue
        name = package[10].split()[0]
        first = os.path.join(outs[0], slug)
        mutant = next(m for m in tsv(os.path.join(first, "mutants.tsv")) if m[0] == name)
        alone = [a for a in tsv(os.path.join(first, "alone.tsv")) if a[0] == name]
        kind = "crash" if any(a[2] == "running" for a in alone) else "failure"
        props = {(p[0], os.path.basename(p[1])) for p in tsv(os.path.join(first, "props.tsv")) if len(p) > 1}
        revid = package[10].split(" ", 1)[1]
        root = first
        for out in outs:
            candidate = os.path.join(out, slug)
            path = os.path.join(candidate, "revid.json")
            if os.path.exists(path) and os.path.getsize(path) > 0:
                root = candidate
                wall = os.path.join(candidate, "wall.txt")
                if os.path.exists(wall):
                    words = open(wall).read().split()
                    meta = open(os.path.join(out, "meta.txt")).read().split()
                    cap = meta[meta.index("cap") + 1] if "cap" in meta else "?"
                    revid = "exit=%s wall=%s (rerun, cap %s s)" % (words[1], words[5], cap)
                break
        path = os.path.join(root, "revid.json")
        row = [slug, "%s %s %s:%s" % (name, mutant[4], mutant[2], mutant[3]), kind, mutant[8], revid]
        if os.path.getsize(path) == 0:
            print("\t".join(row + ["(no report)"] * 7 + ["-", "-"]))
            continue
        report = json.load(open(path))
        prop, every = collections.Counter(), collections.Counter()
        timeouts = sum(c["outcome"]["kind"] == "TIMEOUT" for r in report["rows"] for c in r["cells"].values())
        for r in report["rows"]:
            cell = r["cells"].get("R00")
            if not cell or cell["outcome"]["kind"] == "PASS":
                continue
            every[cell["outcome"]["kind"]] += 1
            if (r["id"]["name"].split("(")[0], os.path.basename(r.get("file", ""))) in props:
                prop[cell["outcome"]["kind"]] += 1
        arm = next(a for a in report["timing"]["arms"] if a["arm"] == "R00")
        seen = streams(root, props)
        row += [counts(prop), counts(every), str(timeouts), str(len(report["rows"])),
                ", ".join(f["rule"] for f in report["run_findings"]) or "-",
                "%d, %.0f" % (arm["reruns"]["times"], arm["reruns"]["seconds"]),
                "%d, %.0f" % (arm["repeats"]["times"], arm["repeats"]["seconds"]),
                "%.1f (%s)" % seen[0] if seen else "-", "%.1f (%s)" % seen[1] if seen else "-"]
        print("\t".join(row))


if __name__ == "__main__":
    main()
