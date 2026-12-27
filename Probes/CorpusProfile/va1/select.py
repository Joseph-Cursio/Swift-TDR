#!/usr/bin/env python3
"""The tuning PRs VA-1 reads: those with at least one non-unchanged row in the draw's static screen.

usage: select.py <draw>      (from the repository root)
Prints TSV: label, id, base, head, cutoff, build status, order. `order` runs swift-homomorphic-encryption last (SW-20's
slow package). Every PR is listed, the ones that do not build included; run.sh takes the labels to run.
"""
import json
import pathlib
import re
import sys

draw = pathlib.Path("docs/corpus/draws") / sys.argv[1]
screen = {pr["id"]: pr for pr in json.loads((draw / "screen.json").read_text())["prs"]}
build = {pr["id"]: pr for pr in json.loads((draw / "build.json").read_text())["prs"]}
rows = []
for identifier, pr in screen.items():
    if not any(count for name, count in (pr.get("classes") or {}).items() if name != "unchanged"):
        continue
    record = build[identifier]
    label = re.sub(r"[^A-Za-z0-9.]+", "_", identifier.replace("#", "-").rsplit("-", 1)[0]) + "-" + identifier.rsplit("#", 1)[1]
    rows.append((identifier.startswith("apple/swift-homomorphic"), label, identifier, pr["landed_base"], pr["landed_head"],
                 record["cutoff"], record["status"]))
print("label", "id", "base", "head", "cutoff", "status", sep="\t")
for row in sorted(rows):
    print(*row[1:], sep="\t")
