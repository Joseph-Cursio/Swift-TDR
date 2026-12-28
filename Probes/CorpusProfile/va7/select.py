#!/usr/bin/env python3
"""VA-7's changed-line coverage: the PRs measured, and the mutation subsample, from one draw's committed files.

python3 -I Probes/CorpusProfile/va7/select.py DRAW > Probes/CorpusProfile/va7/sample-DRAW.tsv

Eligible: both landed sides build with no repair (build.json `builds`), at least one production path changes and the head
has a test target (screen.json). Every eligible PR is measured. `mutation` is the PR's place in the mutation subsample,
empty when it is not in it: eligible PRs in ascending SHA-256 of "<draw seed>|mutation|<repository id>|<number>", the
first of each repository, the first 12 repositories. It is fixed here, before any coverage is known.

Columns: label, id, base, head, cutoff, mutation.
"""
import hashlib
import json
import re
import sys

ROOT = f"docs/corpus/draws/{sys.argv[1]}/"
REPOSITORIES = 12


def load(name):
    with open(ROOT + name, encoding="utf-8") as handle:
        return json.load(handle)


draw = load("draw.json")
screen = {pr["id"]: pr for pr in load("screen.json")["prs"]}
build = {pr["id"]: pr for pr in load("build.json")["prs"]}
eligible = [pr for pr in draw["prs"] if build[pr["id"]]["status"] == "builds"
            and screen[pr["id"]]["changed_paths"].get("production", 0) and screen[pr["id"]]["test_targets_head"]]


def rank(pr):
    return hashlib.sha256(f"{draw['seed']}|mutation|{pr['database_id']}|{pr['number']}".encode()).hexdigest()


place, seen = {}, set()
for pr in sorted(eligible, key=rank):
    repository = pr["id"].split("#")[0]
    if repository not in seen and len(seen) < REPOSITORIES:
        seen.add(repository)
        place[pr["id"]] = len(seen)
print("label", "id", "base", "head", "cutoff", "mutation", sep="\t")
for pr in sorted(eligible, key=lambda pr: pr["id"]):
    entry, repository = build[pr["id"]], pr["id"].split("#")[0]
    print(re.sub(r"[^A-Za-z0-9_.]", "_", repository) + f"-{pr['number']}", pr["id"], entry["landed_base"],
          entry["landed_head"], entry["cutoff"], place.get(pr["id"], ""), sep="\t")
