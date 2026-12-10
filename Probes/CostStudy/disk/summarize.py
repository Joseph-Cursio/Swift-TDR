"""The table in ../results/disk.md from run-all.sh's output.

python3 -I summarize.py OUT

OUT/runs.tsv (sample.sh), OUT/<label>.samples.tsv, OUT/reference/reference.tsv (reference.sh).
Sizes in MiB (KiB / 1024).
"""

import collections
import json
import math
import os
import sys


def mib(kib):
    return kib / 1024.0


def median(values):
    ordered = sorted(values)
    n = len(ordered)
    return ordered[n // 2] if n % 2 else (ordered[n // 2 - 1] + ordered[n // 2]) / 2


def nearest_rank(values, q):
    ordered = sorted(values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)]


def peak_parts(path):
    """The sample with the largest run directory, its top-level breakdown, when it came, and the
    time from the first sample at 90 % of the peak or more to the last."""
    best = None
    first = None
    series = []
    with open(path) as handle:
        for line in handle:
            f = line.rstrip("\n").split("\t")
            t, kb = float(f[0]), int(f[1])
            first = t if first is None else first
            series.append((t, kb))
            if best is None or kb > best[1]:
                parts = dict(p.split("=") for p in f[3].split(";") if p) if len(f) > 3 else {}
                best = (t - first, kb, parts)
    high = [t for t, kb in series if kb >= 0.9 * best[1]]
    return best + (high[-1] - high[0],)


def other_files_max(path):
    """The largest total, over every sample, of the run directory's top-level entries other than
    the two workspaces (per-arm runs/<n>/ homes, tmp, streams, logs), in KiB."""
    largest = 0
    with open(path) as handle:
        for line in handle:
            f = line.rstrip("\n").split("\t")
            parts = dict(p.split("=") for p in f[3].split(";") if p) if len(f) > 3 else {}
            other = sum(int(v) for k, v in parts.items()
                        if k not in (".", "base", "head") and not k.startswith("/"))
            largest = max(largest, other)
    return largest


def hybrids_run(path):
    """The hybrid arms E94's timing block shows with time spent, or '?' without a report."""
    try:
        with open(path) as handle:
            arms = json.load(handle).get("timing", {}).get("arms", [])
    except (OSError, ValueError):
        return "?"
    ran = [a["arm"] for a in arms if a["arm"] in ("R01", "R10") and a.get("seconds", 0) > 0]
    return "+".join(ran) if ran else "none"


def main():
    out = sys.argv[1]
    ref = collections.defaultdict(dict)
    with open(os.path.join(out, "reference", "reference.tsv")) as handle:
        for line in handle:
            f = line.rstrip("\n").split("\t")
            ref[f[0]][f[1]] = {"tree": int(f[2]), "build": int(f[3]), "total": int(f[4]), "exit": int(f[5]),
                               "seconds": float(f[6])}
    print("| PR | revid exit | Wall (s) | Samples | Load before→after | Hybrids run | Peak run dir (MiB) | At (s) | ≥ 90 % of peak (s) | Peak breakdown, entries ≥ 1 MiB (MiB) "
          "| Other run files, max over samples (MiB) "
          "| df delta peak (MiB) | Trees base + head (MiB) | .build base + head (MiB) | Budget: 2 trees + .build (MiB) "
          "| Peak ÷ budget | SwiftPM cache before→after (MiB) |")
    print("|" + "---|" * 17)
    ratios = []
    with open(os.path.join(out, "runs.tsv")) as handle:
        for line in handle:
            f = line.rstrip("\n").split("\t")
            label, ec, wall, n, peak, peakdf = f[0], int(f[1]), float(f[2]), int(f[3]), int(f[4]), int(f[5])
            cache_b, cache_a, lb, la = f[6], f[7], f[8], f[9]
            at, kb, parts, high = peak_parts(os.path.join(out, label + ".samples.tsv"))
            assert kb == peak
            r = ref[label]
            budget = r["base"]["total"] + r["head"]["total"]
            ratio = peak / budget
            ratios.append(ratio)
            shown = ", ".join("%s %.0f" % (k, mib(int(v))) for k, v in sorted(parts.items())
                              if k != "." and not k.startswith("/") and int(v) >= 1024)
            other = other_files_max(os.path.join(out, label + ".samples.tsv"))
            hybrids = hybrids_run(os.path.join(out, label + ".json"))
            print("| %s | %d | %.0f | %d | %s→%s | %s | %.0f | %.0f | %.0f | %s | %.1f | %.0f | %.1f + %.1f | %.0f + %.0f | %.0f | %.2f | %.0f→%.0f |" % (
                label, ec, wall, n, lb, la, hybrids, mib(peak), at, high, shown, mib(other), mib(peakdf),
                mib(r["base"]["tree"]), mib(r["head"]["tree"]), mib(r["base"]["build"]), mib(r["head"]["build"]),
                mib(budget), ratio, mib(int(cache_b or 0)), mib(int(cache_a or 0))))
    print("\nPeak ÷ budget: median %.2f, p90 %.2f (nearest rank), max %.2f, n=%d" % (
        median(ratios), nearest_rank(ratios, 0.9), max(ratios), len(ratios)))


if __name__ == "__main__":
    main()
