#!/usr/bin/env python3
"""Changed-line coverage per PR and over the sample, from guest.sh's output. Definitions: ../README.md, `va7/`.

python3 -I Probes/CorpusProfile/va7/summarize.py condense RESULTS_DIR [RESULTS_DIR ...] > runs.tsv
python3 -I Probes/CorpusProfile/va7/summarize.py report DRAW runs.tsv > report.md

A label found in several results directories is read from the last one that finished it. The guest's files are third-party
output: only counts leave `condense`.
"""
import collections
import csv
import json
import math
import os
import re
import statistics
import sys

FIELDS = ["label", "status", "head_run", "head_lines", "base_run", "base_lines", "raw_run", "raw_lines", "hunks_run", "hunks",
          "files", "files_unmapped", "bundle_run", "bundle_lines", "note"]


def lcov(path):
    """{file: {line: count}}. llvm-cov repeats no line within a file."""
    counts, current = {}, None
    if os.path.exists(path):
        for line in open(path, encoding="utf-8", errors="replace"):
            if line.startswith("SF:"):
                current = counts.setdefault(line[3:].rstrip("\n"), {})
            elif line.startswith("DA:") and current is not None:
                number, count = line[3:].split(",")[:2]
                current[int(number)] = max(current.get(int(number), 0), int(count))
    return counts


def hunks(path):
    """(base file, head file, deleted [(line, text)], added [(line, text)]) per hunk of a -U0 diff."""
    old = new = None
    result, before, after, left, right = [], 0, 0, 0, 0
    for line in open(path, encoding="utf-8", errors="replace").read().split("\n"):
        if left or right:
            if line.startswith("-"):
                result[-1][2].append((before, line[1:])); before += 1; left -= 1
            elif line.startswith("+"):
                result[-1][3].append((after, line[1:])); after += 1; right -= 1
            continue
        if line.startswith("--- "):
            old = line[6:].rstrip("\t") if line != "--- /dev/null" else None
        elif line.startswith("+++ "):
            new = line[6:].rstrip("\t") if line != "+++ /dev/null" else None
        elif match := re.match(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", line):
            before, after = int(match[1]), int(match[3])
            left, right = int(match[2] or 1), int(match[4] or 1)
            result.append((old, new, [], []))
    return result


def code(text):
    text = text.strip()
    return bool(text) and not text.startswith(("//", "/*", "*/")) and not re.match(r"\*(\s|$)", text)


def condense(directories):
    rows = {}
    for directory in directories:
        steps = collections.defaultdict(dict)
        for line in open(os.path.join(directory, "log.tsv"), encoding="utf-8"):
            label, side, step, status, _ = line.rstrip("\n").split("\t")
            steps[label][side, step] = int(status)
        done = set(open(os.path.join(directory, "done.txt"), encoding="utf-8").read().split())
        for label in sorted(steps):
            if label in done:
                rows[label] = measure(directory, label, steps[label])
    writer = csv.DictWriter(sys.stdout, FIELDS, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows[label] for label in sorted(rows))


def measure(directory, label, steps):
    path = lambda suffix: os.path.join(directory, f"{label}.{suffix}")
    changes = hunks(path("diff"))
    sides = {side: lcov(path(f"{side}.all.lcov")) for side in ("base", "head")}
    bundles = {side: lcov(path(f"{side}.bundles.lcov")) for side in ("base", "head")}
    row = dict.fromkeys(FIELDS, 0) | {"label": label}
    needed, files, unmapped = set(), set(), set()
    for old, new, deleted, added in changes:
        side, file, lines = ("head", new, added) if added else ("base", old, deleted)
        needed.add(side)
        files.add(file)
        counts = sides[side].get(file)
        if counts is None:
            unmapped.add(file)
            continue
        raw = [counts[n] for n, _ in lines if n in counts]
        kept = [counts[n] for n, text in lines if n in counts and code(text)]
        linked = bundles[side].get(file, {})
        in_bundle = [linked[n] for n, text in lines if n in linked and code(text)]
        for prefix, values in ((side, kept), ("raw", raw), ("bundle", in_bundle)):
            row[f"{prefix}_run"] += sum(1 for v in values if v)
            row[f"{prefix}_lines"] += len(values)
        row["hunks"] += bool(kept)
        row["hunks_run"] += any(kept)
    row["files"], row["files_unmapped"] = len(files), len(unmapped)
    notes, broken, stopped = [], False, False
    if ("-", "revid-skipped") not in steps and steps.get(("-", "revid"), 1):
        notes.append("revid run failed")
    for side in sorted(needed):
        if steps.get((side, "build"), 1) or (side, "no-profile") in steps or (side, "no-bundle") in steps or steps.get((side, "merge"), 1) \
                or steps.get((side, "export-all"), 1):
            broken = True
            notes.append(f"{side} not measured")
        if (side, "crashed") in steps:
            stopped = True
            notes.append(f"{side} crashed")
        if (side, "no-pins") in steps:
            notes.append(f"{side} resolved without the cutoff")
        if steps.get((side, "export-bundles"), 1):
            row["bundle_run"] = row["bundle_lines"] = ""
        for channel in ("swift-testing", "xctest"):
            status = steps.get((side, channel), 0)
            if status in (124, 137, 143):
                stopped = True
                notes.append(f"{side} {channel} stopped")
            elif status:
                notes.append(f"{side} {channel} failed")
    lines = row["head_lines"] + row["base_lines"]
    row["status"] = "not-measured" if broken else "incomplete" if stopped else "measured" if lines else "no-executable-line"
    row["note"] = ", ".join(notes)
    return row


def percent(part, whole):
    return f"{100 * part / whole:.1f} %" if whole else "-"


def report(draw, path):
    root = f"docs/corpus/draws/{draw}/"
    screen = {p["id"]: p for p in json.load(open(root + "screen.json", encoding="utf-8"))["prs"]}
    build = {p["id"]: p for p in json.load(open(root + "build.json", encoding="utf-8"))["prs"]}
    here = os.path.dirname(os.path.abspath(__file__))
    sample = list(csv.DictReader(open(f"{here}/sample-{draw}.tsv", encoding="utf-8"), delimiter="\t"))
    rows = {r["label"]: r for r in csv.DictReader(open(path, encoding="utf-8"), delimiter="\t")}
    for row in rows.values():
        for field in FIELDS[2:-1]:
            row[field] = int(row[field] or -1)
    changing = [i for i in screen if screen[i]["changed_paths"].get("production", 0)]
    no_target = [i for i in changing if not screen[i]["test_targets_head"]]
    unbuilt = [i for i in changing if screen[i]["test_targets_head"] and build[i]["status"] != "builds"]
    status = collections.Counter(rows[s["label"]]["status"] if s["label"] in rows else "not-run" for s in sample)
    print(f"# Changed-line coverage, {draw}\n")
    print("Generated by `Probes/CorpusProfile/va7/summarize.py`; definitions in `Probes/CorpusProfile/README.md`.\n")
    print("| PRs that change production code | " + str(len(changing)) + " |\n|---|---|")
    print(f"| No test target at the head | {len(no_target)} |")
    print(f"| A test target, but a side does not build or needed a repair | {len(unbuilt)} |")
    for name in ("measured", "incomplete", "no-executable-line", "not-measured", "not-run"):
        print(f"| In the sample: {name} | {status[name]} |")
    total = lambda r: (r["head_run"] + r["base_run"], r["head_lines"] + r["base_lines"])
    measured = [(s, rows[s["label"]]) for s in sample if s["label"] in rows and rows[s["label"]]["status"] == "measured"]
    shares = sorted(total(r)[0] / total(r)[1] for _, r in measured)
    if shares:
        repositories = collections.defaultdict(list)
        for s, r in measured:
            repositories[s["id"].split("#")[0]].append(total(r)[0] / total(r)[1])
        means = [statistics.mean(v) for v in repositories.values()]
        quarter = statistics.quantiles(shares, n=4, method="inclusive") if len(shares) > 1 else shares * 3
        run, lines = (sum(total(r)[k] for _, r in measured) for k in (0, 1))
        print(f"\n| Over the {len(shares)} measured PRs ({len(repositories)} repositories) | |\n|---|---|")
        print(f"| Median PR | {100 * statistics.median(shares):.1f} % |")
        # Order statistics of a binomial with p = 1/2, for independent PRs; PRs of one repository are not.
        size, tail, rank = len(shares), 0.0, 0
        while tail + math.comb(size, rank) / 2 ** size <= .025:
            tail, rank = tail + math.comb(size, rank) / 2 ** size, rank + 1
        if rank:
            print(f"| 95 % limits on the population's median, PRs taken as independent | "
                  f"{100 * shares[rank - 1]:.1f} %, {100 * shares[size - rank]:.1f} % |")
        print(f"| Quartiles | {100 * quarter[0]:.1f} %, {100 * quarter[2]:.1f} % |")
        print(f"| Median of repository means | {100 * statistics.median(means):.1f} % |")
        print(f"| All changed lines pooled | {run} of {lines}, {percent(run, lines)} |")
        big = max(repositories, key=lambda k: sum(total(r)[1] for s, r in measured if s["id"].split("#")[0] == k))
        rest = [total(r) for s, r in measured if s["id"].split("#")[0] != big]
        a, b = (sum(t[k] for t in rest) for k in (0, 1))
        print(f"| Pooled without {big}, the repository with the most lines | {a} of {b}, {percent(a, b)} |")
        for name, prefix in (("With blank and comment lines", "raw"), ("Test bundles only (code no test links left out)", "bundle")):
            known = [r for _, r in measured if r[f"{prefix}_lines"] >= 0]
            a, b = (sum(r[f"{prefix}_{k}"] for r in known) for k in ("run", "lines"))
            print(f"| {name}, pooled over {len(known)} PRs | {a} of {b}, {percent(a, b)} |")
        partial = [total(r) for r in rows.values() if r["status"] == "incomplete" and total(r)[1]]
        if partial:
            low, high = shares + [a / b for a, b in partial], shares + [1.0] * len(partial)
            print(f"| Median PR with the {len(partial)} incomplete PRs, between | {100 * statistics.median(low):.1f} % and "
                  f"{100 * statistics.median(high):.1f} % |")
        a, b = (sum(r[k] for _, r in measured) for k in ("hunks_run", "hunks"))
        print(f"| Hunks with an executed line, pooled | {a} of {b}, {percent(a, b)} |")
        bands = [("0 %", lambda x: x == 0), ("above 0, below 50 %", lambda x: 0 < x < .5),
                 ("50 to below 80 %", lambda x: .5 <= x < .8), ("80 to below 100 %", lambda x: .8 <= x < 1),
                 ("100 %", lambda x: x == 1)]
        for name, test in bands:
            print(f"| PRs at {name} | {sum(map(test, shares))} |")
    print("\n| PR | Status | Run / executable changed lines | Coverage | Head side | Base side | Hunks | Files (no mapping) | Note |")
    print("|---|---|---|---|---|---|---|---|---|")
    for s in sample:
        r = rows.get(s["label"])
        if not r:
            print(f"| {s['id']} | not-run | | | | | | | |")
            continue
        run, lines = total(r)
        shown = percent(run, lines) if r["status"] in ("measured", "incomplete") else "-"
        print(f"| {s['id']} | {r['status']} | {run} / {lines} | {shown} | {r['head_run']} / {r['head_lines']} | "
              f"{r['base_run']} / {r['base_lines']} | {r['hunks_run']} / {r['hunks']} | {r['files']} ({r['files_unmapped']}) | {r['note']} |")


if sys.argv[1] == "condense":
    condense(sys.argv[2:])
else:
    report(sys.argv[2], sys.argv[3])
