#!/usr/bin/env python3
"""VA-1 (SM-5): each tuning PR's Indeterminate share of its non-unchanged rows, exact where a report exists, else bounded.

usage: summarize.py <draw>      (from the repository root; reads va1/sample-<draw>.tsv and results/va1-<draw>-*.tsv)

Exact: a run whose two production arms built, condensed by condense.py: VA-7's macOS run where there is one, else `run.sh`'s Linux run.
Indeterminate is the row's primary level.
Bounded: no such run, so the share comes from committed macOS records:
- the static screen's classes: N non-unchanged and U unchanged rows;
- a base that does not build, needed compile repair or is red (EX-13), or hybrids gated for the whole package: taken as 1,
  every such row being B1 or H1. As an upper bound that cannot be wrong; the true share can be lower, since N4, N5, M9
  and X5 read R11 alone;
- `corpus-macos-linux.tsv` (8c91a71): a held row's primary is U1, so at least held - U non-unchanged rows are determinate.
  Rows in k are not counted: k looks at one pair of cells, and the row's primary can still be Indeterminate;
- `reports.jsonl` (387be53, the VA-8 sweep): the cells per arm, used only where no row is meaningful in R10, so every
  non-unchanged row reads R01 and R11. There DNC(unit) in R01 is N2, and only another cell without a verdict can make a
  row Indeterminate. Elsewhere the record cannot be used: it has no trace of a selection-dependent cell (EX-6).
"""
import collections
import csv
import json
import math
import pathlib
import statistics
import sys

draw = pathlib.Path("docs/corpus/draws") / sys.argv[1]
sample = pathlib.Path(f"Probes/CorpusProfile/va1/sample-{sys.argv[1]}.tsv")
results = pathlib.Path("Probes/CorpusProfile/results")
screen = {pr["id"]: pr for pr in json.loads((draw / "screen.json").read_text())["prs"]}
build = {pr["id"]: pr for pr in json.loads((draw / "build.json").read_text())["prs"]}
VERDICTS = {"PASS", "XPASS", "FAIL", "ERROR", "CRASH", "TIMEOUT", "ABSENT", "NOT-MEANINGFUL"}

macos = {}
for line in pathlib.Path("Probes/LinuxRepoRun/results/corpus-macos-linux.tsv").read_text().splitlines()[1:79]:
    fields = line.split("\t")
    macos[fields[0]] = (fields[3], fields[10])
sweep = {}
for line in pathlib.Path("Probes/CostStudy/sweep/results/reports.jsonl").read_text().splitlines():
    record = json.loads(line)
    if record["k"] == -1:
        sweep[record["id"]] = record


linux, runs = collections.defaultdict(list), collections.defaultdict(list)
for name, into in (("runs", linux), ("runs-macos", runs)):
    for row in csv.DictReader((results / f"va1-{sys.argv[1]}-{name}.tsv").open(), delimiter="\t"):
        into[row["label"]].append(row)
on_macos = set(runs)
for label, rows in linux.items():
    runs.setdefault(label, rows)
classes_now = collections.defaultdict(dict)
for row in csv.DictReader((results / f"va1-{sys.argv[1]}-classes.tsv").open(), delimiter="\t"):
    classes_now[row["label"]][row["class"]] = int(row["rows"])


def exact(label, runs=runs):
    rows = [row for row in runs[label] if row["class"] != "unchanged"]
    if not rows:
        return None
    arms = rows[0]["arms"].split("/")
    if arms[0] != "ran" or arms[3] != "ran":
        return None
    reasons = collections.Counter()
    for row in rows:
        if row["level"] == "indeterminate":
            reasons[row["reason"]] += int(row["rows"])
    return sum(reasons.values()), sum(int(row["rows"]) for row in rows), reasons


def bounds(identifier, label):
    pr, classes = screen[identifier], screen[identifier]["classes"]
    total = sum(count for name, count in classes.items() if name != "unchanged")
    if build[identifier]["status"] in ("both-broken", "base-broken"):
        return 1, 1, "base does not build (B1)"
    arms, headline = macos.get(label, ("", ""))
    if "base-broken" in headline:
        return 1, 1, "broken base (B1)"
    if build[identifier].get("repaired_files_base"):
        return 1, 1, "base tests repaired (B1)"
    if pr["manifest_package_level"] or arms.count("harness-incompatible") == 2:
        return 1, 1, "every hybrid gated (H1)"
    uppers = [(total, "no usable record")]
    if headline:
        held = int(headline.split("/")[2])
        uppers.append((total - max(0, held - classes.get("unchanged", 0)), "held rows"))
    record = sweep.get(identifier)
    if record and any("no row is meaningful in R10" in arm["status_detail"] for arm in record["arms"]):
        doubtful = sum(count for arm in ("R01", "R11") for outcome, count in record["cells"][arm].items()
                       if outcome not in VERDICTS and (arm, outcome) != ("R01", "DNC(unit)"))
        uppers.append((min(total, doubtful), "cells per arm"))
    upper, source = min(uppers)
    return 0, upper / total, source


table = []
for row in csv.DictReader(sample.open(), delimiter="\t"):
    identifier, label = row["id"], row["label"]
    found = exact(label)
    cutoff_kept = not any("not applied" in d or "could not be met" in d for d in build[identifier]["resolution_disclosures"])
    built = row["status"].startswith("builds")
    low, high, source = bounds(identifier, label)
    entry = {"id": identifier, "label": label, "built": built, "strict": built and cutoff_kept, "macos": (low, high)}
    if found and built:
        count, total, reasons = found
        entry.update(low=count / total, high=count / total, count=f"{count}/{total}",
                     source=("run: " if label in on_macos else "Linux run: ") + (", ".join(f"{k} {v}" for k, v in sorted(reasons.items())) or "none"))
    else:
        n = sum(c for name, c in screen[identifier]["classes"].items() if name != "unchanged")
        entry.update(low=low, high=high, count=f"?/{n}" if low != high else f"{round(high * n)}/{n}", source=source)
    table.append(entry)

print(f"# VA-1 on {sys.argv[1]}: Indeterminate share of non-unchanged rows, per PR\n")
print("| PR | Rows | Share | From | Bound from the macOS records |\n|---|---|---|---|---|")
percent = lambda low, high: f"{100 * high:.1f} %" if low == high else f"{100 * low:.0f}-{100 * high:.1f} %"
for e in sorted(table, key=lambda e: (e["high"], e["id"])):
    print(f"| {e['id']}{'' if e['strict'] else ' (cutoff not applied on macOS)' if e['built'] else ' (not built)'} | {e['count']} | "
          f"{percent(e['low'], e['high'])} | {e['source']} | {percent(*e['macos'])} |")


def median_limits(values):
    """The order statistics that hold the population median with at least 95 % confidence (binomial, distribution-free)."""
    ordered, n, tail, k = sorted(values), len(values), 0.0, 0
    while tail + math.comb(n, k) / 2 ** n <= 0.025:
        tail += math.comb(n, k) / 2 ** n
        k += 1
    return ordered[k - 1], ordered[n - k]


print("\n| Population | PRs (repositories) | Median, between | 95 % limits, open PRs at 0 | 95 % limits, open PRs at their upper bound | "
      "Median of repository means, upper | At or below 50 % | Above 50 % | Of those, at 100 % | Open | "
      "More PRs above 50 % the answer survives |\n|---|---|---|---|---|---|---|---|---|---|---|")
for name, chosen in (("Buildable per §16 M0", [e for e in table if e["strict"]]), ("Both sides build", [e for e in table if e["built"]]),
                     ("Every drawn PR with such a row", table)):
    lows, highs = [e["low"] for e in chosen], [e["high"] for e in chosen]
    below = sum(value <= 0.5 for value in highs)
    above = [value for value in lows if value > 0.5]
    is_open = [low <= 0.5 < high for low, high in zip(lows, highs)]
    repositories = collections.defaultdict(list)
    for e in chosen:
        repositories[e["id"].split("#")[0]].append(e["high"])
    per_repository = statistics.median(statistics.mean(values) for values in repositories.values())
    limits = [" to ".join(f"{100 * value:.1f} %" for value in median_limits(values))
              for values in ([0 if flag else high for flag, high in zip(is_open, highs)], highs)]
    # Every open PR is above 50 % already; move the largest of the rest to 100 % until the median passes 50 %.
    ordered, spare = sorted(highs), 0
    while spare < below:
        moved = ordered[:below - spare - 1] + [1.0] * (len(ordered) - below + spare + 1)
        if statistics.median(moved) > 0.5:
            break
        spare += 1
    print(f"| {name} | {len(chosen)} ({len(repositories)}) | {percent(statistics.median(lows), statistics.median(highs))} | "
          f"{limits[0]} | {limits[1]} | {100 * per_repository:.1f} % | {below} | {len(above)} | {sum(v == 1 for v in above)} | "
          f"{sum(is_open)} | {spare} |")

# SM-5's breakdown, over the PRs with an exact figure from a run, and the medians with N2 and M11 counted as well.
for name, key in (("buildable per §16 M0", "strict"), ("both sides build", "built")):
    measured = [e for e in table if e[key] and "run: " in e["source"]]
    totals, prs, every, shares, wider = collections.Counter(), collections.defaultdict(list), 0, [], []
    for e in measured:
        count, total, reasons = exact(e["label"])
        uninformative = sum(int(row["rows"]) for row in runs[e["label"]] if row["class"] != "unchanged" and row["rule"] in ("N2", "M11"))
        shares.append(count / total)
        wider.append((count + uninformative) / total)
        every += total
        for reason, number in reasons.items():
            totals[reason] += number
            prs[reason].append((number, e["id"]))
    everything = sum(totals.values())
    print(f"\n{len(measured)} PRs with a run ({name}) hold {every} non-unchanged rows, {everything} of them Indeterminate. Their median share is "
          f"{100 * statistics.median(shares):.1f} %, and {100 * statistics.median(wider):.1f} % if N2 and M11 rows counted too.\n")
    print("| Reason | Rows | Of the Indeterminate rows | PRs | Largest |\n|---|---|---|---|---|")
    for reason, number in sorted(totals.items(), key=lambda item: (-item[1], item[0])):
        largest = max(prs[reason])
        print(f"| {reason} | {number} | {100 * number / everything:.1f} % | {len(prs[reason])} | {largest[1]}, {largest[0]} |")
print()
for e in table:
    low, high = e["macos"]
    if "run: " in e["source"] and not low - 1e-9 <= e["low"] <= high + 1e-9:
        print(f"- outside its macOS bound: {e['id']}, {percent(e['low'], e['high'])} against {percent(low, high)}")
    if classes_now[e["label"]] != screen[e["id"]]["classes"]:
        print(f"- classes differ from the screen's: {e['id']}, {'run' if e['source'].startswith('run') else 'bounded'}")

both = [(e, exact(e["label"], linux)) for e in table if e["label"] in on_macos and exact(e["label"], linux)]
same = [e for e, (count, total, _) in both if e["count"] == f"{count}/{total}"]
print(f"- run on macOS and on Linux: {len(both)} PRs, the same counts in {len(same)}" + "".join(
    f"; {e['id']} {e['count']} against {count}/{total}" for e, (count, total, _) in both if e not in same))
