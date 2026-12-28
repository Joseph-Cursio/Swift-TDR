#!/usr/bin/env python3
"""Condenses reports to the counts summarize.py reads, since the reports themselves are too large to commit.

usage: condense.py runs <reports dir>        one line per PR, class, level, rule and reason, from `revid pr --format json`
       condense.py classes <reports dir>     one line per PR and class, from `revid classify --format json`
"""
import collections
import json
import pathlib
import sys

mode, folder = sys.argv[1], pathlib.Path(sys.argv[2])


def reason(row, primary):
    if primary["level"] != "indeterminate":
        return "-"
    outcomes = [cell["label"] for cell in row["cells"].values()]
    if primary["rule"] == "H1":
        # H1's own reason, since a gated row can also be without a result in a production arm.
        text = primary.get("reason", "")
        if "HARNESS-INCOMPATIBLE" not in text:
            return "no result in a production arm"
        # Both spellings mean every hybrid cell is gated; SM-5 wants the inherited-field changes on their own.
        if "cannot be compared" in text or "manifest not comparable" in text:
            return "manifest not comparable"
        return "inherited package-level field" if "package-level manifest difference" in text else "target declaration"
    if primary["rule"] == "B1":
        return "base broken"
    if primary["rule"] == "M8":
        return "API-forced edit"
    if "selection-dependent" in primary.get("reason", ""):
        return "selection-dependent"
    named = {outcome.split("(")[0] if outcome.startswith("FLAKY") else outcome for outcome in outcomes}
    return "+".join(sorted(o for o in named if o.startswith("DNC(") or o in ("NOT-RUN", "INFRA", "FLAKY", "UNATTRIBUTED"))) or "other"


if mode == "runs":
    print("label", "arms", "class", "level", "rule", "reason", "rows", sep="\t")
else:
    print("label", "class", "rows", sep="\t")
for path in sorted(folder.glob("*.json")):
    try:
        report = json.loads(path.read_text())
    except ValueError:
        print(f"{path.name}: no report (see log.tsv), skipped", file=sys.stderr)
        continue
    counts = collections.Counter()
    for row in report["rows"] if mode == "runs" else report["result"]["rows"]:
        if mode == "classes":
            counts[(row["class"],)] += 1
            continue
        verdict = row["verdict"]
        primary = next(f for f in verdict["findings"] if f["rule"] == verdict["primary"])
        counts[(row["class"], primary["level"], primary["rule"], reason(row, primary))] += 1
    lead = [path.stem]
    if mode == "runs":
        lead.append("/".join(arm["status"] for arm in sorted(report["header"]["arms"], key=lambda arm: arm["arm"])))
    for key, count in sorted(counts.items()):
        print(*lead, *key, count, sep="\t")
