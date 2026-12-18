"""The labelling pilot's PRs (docs/corpus/labelling-coordinator.md, "The pilot"), printed as a TSV.

python3 -I Probes/Labelling/pilot.py DRAW [--corpus DIR] [--record RECORD] > docs/corpus/labelling/DRAW/pilot.tsv

Reads the draw's draw.json and sheet.tsv, and VA-8's record.tsv (default Probes/CostStudy/sweep/results/record.tsv).
Nothing here reads a key column, so the selection is the same before and after labelling.

Each PR falls in one cell of three halves:
  T / noT          its strata include new, modified, dropped or silenced (a test change, VA-7), or not
  build / broken   build_status is builds or builds-with-repair, or not
  multi / single   record.tsv's own_commits is at least 2 (the PR gets a commit packet), or not
PRs with more than MAX_OWN own commits are left out of the pilot (not of the main round).

The walk: every PR in ascending SHA-256 of "<draw seed>|pilot|<repository database id>|<number>" (RankHash's
seed|purpose|identity form, with its own purpose so it is independent of the draw's ranks). A PR is taken when its
cell is under QUOTA and no PR of its repository was taken. The rows after the pilot's are the same walk's next
PRs, PER_CELL per cell, still one per repository: the replacements and a second pilot.

Standard output (committed): pr, role (pilot | replacement), position (in the walk, from 1), rank (the hash). The
cells are revid output (strata from classification, build status from `revid pr`), so they go to standard error
only: labellers can read the committed file, and must learn nothing from it.
"""

import collections
import csv
import hashlib
import json
import os
import sys

TEST_CHANGE = {"new", "modified", "dropped", "silenced"}
BUILT = ("builds", "builds-with-repair")
MAX_OWN = 10
PER_CELL = 2
QUOTA = collections.OrderedDict([
    ("T/build/multi", 3), ("T/build/single", 2), ("T/broken/multi", 1), ("T/broken/single", 1),
    ("noT/build/multi", 1), ("noT/build/single", 1), ("noT/broken/multi", 1), ("noT/broken/single", 1),
])


def tsv(path):
    with open(path, encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE))


def main(argv):
    rest, draw, corpus = list(argv), None, "docs/corpus"
    record_path = "Probes/CostStudy/sweep/results/record.tsv"
    while rest:
        arg = rest.pop(0)
        if arg == "--corpus" and rest:
            corpus = rest.pop(0)
        elif arg == "--record" and rest:
            record_path = rest.pop(0)
        elif draw is None and not arg.startswith("-"):
            draw = arg
        else:
            sys.exit(f"unexpected argument: {arg}\n" + __doc__.strip().splitlines()[2])
    if draw is None:
        sys.exit(__doc__.strip().splitlines()[2])
    directory = os.path.join(corpus, "draws", draw)
    with open(os.path.join(directory, "draw.json"), encoding="utf-8") as handle:
        drawn = json.load(handle)
    sheet = {row["pr"]: row for row in tsv(os.path.join(directory, "sheet.tsv"))}
    record = {row["id"]: row for row in tsv(record_path)}
    missing = [p["id"] for p in drawn["prs"] if p["id"] not in sheet or p["id"] not in record]
    if missing:
        sys.exit(f"not in sheet.tsv or record.tsv: {', '.join(missing)}")

    def cell(pr):
        changed = "T" if set(sheet[pr]["strata"].split(",")) & TEST_CHANGE else "noT"
        built = "build" if sheet[pr]["build_status"] in BUILT else "broken"
        own = int(record[pr]["own_commits"])
        return None if own > MAX_OWN else f"{changed}/{built}/{'multi' if own >= 2 else 'single'}"

    def rank(pr):
        return hashlib.sha256(f"{drawn['seed']}|pilot|{pr['database_id']}|{pr['number']}".encode()).hexdigest()

    walk = sorted(drawn["prs"], key=rank)
    taken, spare, repositories, rows = collections.Counter(), collections.Counter(), set(), []
    for position, pr in enumerate(walk, 1):
        name, where = pr["id"], cell(pr["id"])
        if where is None or name.split("#", 1)[0] in repositories:
            continue
        if taken[where] < QUOTA[where]:
            taken[where] += 1
            role = "pilot"
        elif spare[where] < PER_CELL:
            spare[where] += 1
            role = "replacement"
        else:
            continue
        repositories.add(name.split("#", 1)[0])
        rows.append((role, position, name, rank(pr), where, record[name]["own_commits"]))
    short = {c: QUOTA[c] - taken[c] for c in QUOTA if taken[c] < QUOTA[c]}
    if short:
        print(f"cells short of their quota (no PR left in them): {short}", file=sys.stderr)
    rows.sort(key=lambda r: (r[0] != "pilot", r[1]))
    print("for the coordinator only (revid output): role, PR, cell, own commits", file=sys.stderr)
    for role, _, name, _, where, own in rows:
        print(f"  {role}\t{name}\t{where}\t{own}", file=sys.stderr)
    print("\t".join(["pr", "role", "position", "rank"]))
    for role, position, name, hashed, _, _ in rows:
        print("\t".join([name, role, str(position), hashed]))


if __name__ == "__main__":
    main(sys.argv[1:])
