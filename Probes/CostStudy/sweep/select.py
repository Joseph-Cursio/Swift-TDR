"""VA-8's sample: the drawn PRs whose commits the VM walks, printed one per line.

python3 -I Probes/CostStudy/sweep/select.py HISTORY [DRAW] [--corpus DIR] > sample-tuning-1.tsv

HISTORY is history.py's output. A PR is walked when at least one landed side builds (build.json, §16 M0)
and has at least two reviewable commits: first-parent commits that are no base-advance merge (CM-4),
change the tree (CM-2) and are not folded (CM-5's fixup!/squash!/amend! subjects). Columns, tab-separated:

  id, clone (the repository's database id), base (the PR-level merge base), head, cutoff (EX-10)
  mode    cost: a test target, both landed sides built without compile repair (a repaired base runs no
          hybrid, EX-13) and resolved per EX-10, and at most LIMIT reviewable commits (CM-18's illustrative
          sweep limit, 15): the walk builds and tests every commit, and revid runs.
          build: any other, where the walk only builds, for VA-8's share of buildable commits.
  pins    pins when build.json says EX-10's cutoff resolved the base, else -
  order   cost PRs only: revid-first with pins (the walk needs them), else revid-first or walk-first over the
          SHA-256 ranking of "va8|<id>", whichever has fewer so far; - for build PRs
  commits the reviewable commits

PRs with one landed side broken are walked too. Those with both broken are counted on stderr, not walked.
A history or classify error other than "no Package.swift" (D23) stops the selection.
"""

import collections
import csv
import hashlib
import json
import os
import sys

BUILT = ("builds", "builds-with-repair")
ONE_SIDE = ("base-broken", "head-broken")
LIMIT = 15


def reviewable(step):
    return step["kind"] in ("commit", "merge") and step["tree"] == "changed" and "fixup" not in step["marks"]


def main(argv):
    history_path, rest = argv[0], list(argv[1:])
    draw, corpus = "tuning-1", "docs/corpus"
    while rest:
        arg = rest.pop(0)
        if arg == "--corpus":
            corpus = rest.pop(0)
        else:
            draw = arg
    directory = os.path.join(corpus, "draws", draw)
    load = lambda name: json.load(open(os.path.join(directory, name), encoding="utf-8"))
    screen = {p["id"]: p for p in load("screen.json")["prs"]}
    build = {p["id"]: p for p in load("build.json")["prs"]}
    clone = {r["name_with_owner"]: r["database_id"] for r in load("draw.json")["repos"]}
    history = collections.defaultdict(list)
    with open(history_path, encoding="utf-8", newline="") as handle:
        for step in csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE):
            history[step["id"]].append(step)
    broken = [(pr, s["error"]) for pr, steps in history.items() for s in steps
              if s["kind"] == "error" or (s["error"] and "no Package.swift" not in s["error"])]
    if broken:
        sys.exit("\n".join(f"{pr}: {error}" for pr, error in broken))
    dropped, chosen = collections.Counter(), []
    for pr, steps in history.items():
        count, entry = sum(map(reviewable, steps)), build[pr]
        if count < 2:
            dropped["fewer than 2 reviewable commits"] += 1
            continue
        if entry["status"] not in BUILT + ONE_SIDE:
            dropped["both landed sides broken, 2 or more reviewable commits"] += 1
            continue
        said = entry["resolution_disclosures"]
        why = ("one landed side broken" if entry["status"] in ONE_SIDE
               else "no test target" if "no-test-target" in screen[pr]["strata"]
               else "needs compile repair" if entry["status"] == "builds-with-repair"
               else "cutoff not applied" if any("not applied" in d or "could not be met" in d for d in said)
               else f"more than {LIMIT} commits" if count > LIMIT else "")
        pins = any(d.startswith("base resolved: cutoff") for d in said)
        chosen.append((hashlib.sha256(f"va8|{pr}".encode()).hexdigest(), pr, why, pins, count))
    modes = collections.Counter("build: " + c[2] if c[2] else "cost" for c in chosen)
    print(f"{len(history)} PRs; walked {len(chosen)} ({dict(sorted(modes.items()))}); "
          f"dropped {dict(sorted(dropped.items()))}", file=sys.stderr)
    orders = collections.Counter({"revid-first": sum(pins and not why for _, _, why, pins, _ in chosen)})
    for _, pr, why, pins, count in sorted(chosen):
        order = "-" if why else "revid-first"
        if not why and not pins:
            order = min(("revid-first", "walk-first"), key=lambda o: orders[o])
            orders[order] += 1
        print("\t".join([pr, str(clone[pr.split("#", 1)[0]]), screen[pr]["reviewed_base"],
                         screen[pr]["reviewed_head"], build[pr]["cutoff"], "build" if why else "cost",
                         "pins" if pins else "-", order, str(count)]))


if __name__ == "__main__":
    main(sys.argv[1:])
