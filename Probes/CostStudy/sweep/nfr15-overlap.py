"""Tier 2 before and after E109, on the PRs that both NFR-15's study and VA-8's timed.

python3 -I Probes/CostStudy/sweep/nfr15-overlap.py [RESULTS] [SAMPLE] [NFR15]

Reads the PR-level `revid` time of results/timings.tsv (387be53, with E109), the per-PR table of
Probes/CostStudy/results/nfr15.md (34cc4cd, before E109) and its cold reference build + test. Both ran in the same VM
configuration, one run each. "per process" is the difference over the later run's test processes. searlsco/splint#32
is left out of the first line: without E109 its Keychain tests ran into the watchdog. The second line takes the whole
NFR-15 sample with these 14 PRs' later readings in place of the earlier ones; the other 13 stay before E109.
p90 by nearest rank, as docs/m0-measurements.md.
"""

import csv
import json
import math
import os
import statistics
import sys

here = os.path.dirname(os.path.abspath(__file__))
defaults = [os.path.join(here, "results"), os.path.join(here, "sample-tuning-1.tsv"),
            os.path.join(here, "..", "results", "nfr15.md")]
results, sample, earlier = sys.argv[1:] + defaults[len(sys.argv) - 1:]
with open(os.path.join(results, "timings.tsv"), encoding="utf-8") as handle:
    later = {r[0]: float(r[3]) for r in csv.reader(handle, delimiter="\t") if r[1] == "-1" and r[2] == "revid"}
with open(os.path.join(results, "reports.jsonl"), encoding="utf-8") as handle:
    reports = {r["name"]: r for r in map(json.loads, handle)}
with open(sample, encoding="utf-8") as handle:
    number = {r[0]: str(n) for n, r in enumerate(csv.reader(handle, delimiter="\t"), 1)}
pairs, mixed = [], []


def described(ratios):
    return (f"median {statistics.median(ratios):.2f}×, p90 {sorted(ratios)[math.ceil(0.9 * len(ratios)) - 1]:.2f}×, "
            f"{sum(r <= 3 for r in ratios)} within 3×, {sum(r > 5 for r in ratios)} above 5×")


print("| PR | 34cc4cd (s) | 387be53 (s) | Test processes | Per process (s) | Tier 2 ÷ cold build + test, before | after |")
print("|---|---|---|---|---|---|---|")
for line in open(earlier, encoding="utf-8"):
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if len(cells) < 9 or "#" not in cells[0]:
        continue
    if cells[0] not in later:
        bound = cells[-1].split("ratio ≤ ")
        ratio = bound[1] if len(bound) == 2 else cells[8]
        if ratio != "—":
            mixed.append(float(ratio.rstrip("×")))
        continue
    before, after, reference = float(cells[5]), later[cells[0]], float(cells[6]) + float(cells[7])
    count = 0
    for arm in reports[number[cells[0]]]["timing"]["arms"]:
        count += sum(c["times"] for kind in ("tests", "selection_tests") for c in arm[kind])
        count += arm["repeats"]["times"] + arm["reruns"]["times"]
    print(f"| {cells[0]} | {before:.1f} | {after:.1f} | {count} | {(after - before) / count:.1f} | "
          f"{before / reference:.2f}× | {after / reference:.2f}× |")
    mixed.append(after / reference)
    if cells[0] != "searlsco/splint#32":
        pairs.append(((after - before) / count, before / reference, after / reference))
print(f"\nWithout splint (n = {len(pairs)}): per process median {statistics.median(p[0] for p in pairs):.1f} s; tier 2 ÷ cold "
      f"build + test before: {described([p[1] for p in pairs])}; after: {described([p[2] for p in pairs])}.")
print(f"\nThe NFR-15 sample with the 14 later readings (n = {len(mixed)}): {described(mixed)}.")
