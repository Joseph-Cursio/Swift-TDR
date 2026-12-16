#!/usr/bin/env python3
"""Compares two directories of `revid pr --format json` reports of the same PRs, row by row.

usage: compare.py <reports A> <reports B> [--order prs.tsv]

Prints a TSV line per PR, then every row whose four cells or primary rule differ. A test that ran on one side
only is listed only when it failed there.
"""
import argparse
import json
import pathlib

ARMS = ("R00", "R01", "R10", "R11")


def rows(report):
    return {json.dumps(row["id"], sort_keys=True): row for row in report["rows"]}


def cells(row):
    return tuple((row["cells"].get(arm) or {}).get("label", "-") for arm in ARMS)


def ran_only(left, right):
    """Whether a test that ran on the left read NOT-RUN on the right, in some arm."""
    return any(b == "NOT-RUN" and a != b for a, b in zip(left, right))


def failed(labels):
    return any(label.startswith(("FAIL", "CRASH", "ERROR", "TIMEOUT", "FLAKY", "UNATTRIBUTED")) for label in labels)


def headline(report):
    values = report["headline"]
    return "/".join(str(values.get(key, "-")) for key in ("changed", "discriminating", "held"))


def multiplier(report):
    return str(report["timing"].get("multiplier", "-"))


def seconds(report):
    return str(round(report["timing"]["total_seconds"]))


def compare(left, right):
    a, b = rows(left), rows(right)
    if set(a) != set(b):
        raise SystemExit("the two reports do not have the same rows")
    counts, others = {"same": 0, "a": 0, "b": 0, "other": 0}, []
    for key, row in a.items():
        x, y = cells(row), cells(b[key])
        rules = row["verdict"].get("primary"), b[key]["verdict"].get("primary")
        if x == y:
            counts["same"] += 1
        elif ran_only(x, y):
            counts["a"] += 1
        elif ran_only(y, x):
            counts["b"] += 1
        else:
            counts["other"] += 1
        one_sided = ran_only(x, y) or ran_only(y, x)
        if (one_sided and (failed(x) or failed(y))) or (not one_sided and (x != y or rules[0] != rules[1])):
            others.append(("/".join(row["id"]["suite_path"] + [row["id"]["name"]]), x, rules[0], y, rules[1]))
    return counts, others


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("a", type=pathlib.Path)
    parser.add_argument("b", type=pathlib.Path)
    parser.add_argument("--order", type=pathlib.Path, default=pathlib.Path(__file__).with_name("prs.tsv"))
    options = parser.parse_args()
    print("pr", "rows", "same cells", "ran only in A", "ran only in B", "other",
          "A changed/discriminating/held", "B changed/discriminating/held", "A multiplier", "B multiplier", "A seconds", "B seconds", sep="\t")
    total, notes = {"same": 0, "a": 0, "b": 0, "other": 0}, []
    for line in options.order.read_text().splitlines():
        repo, number = line.split("\t")[:2]
        name = f"{repo.split('/')[1]}-{number}"
        left, right = (json.loads((side / f"{name}.json").read_text()) for side in (options.a, options.b))
        counts, others = compare(left, right)
        for key, value in counts.items():
            total[key] += value
        print(name, len(left["rows"]), *counts.values(), headline(left), headline(right),
              multiplier(left), multiplier(right), seconds(left), seconds(right), sep="\t")
        notes += [(name, *other) for other in others]
    print("total", sum(total.values()), *total.values(), "", "", "", "", "", "", sep="\t")
    print()
    for name, test, x, rule_x, y, rule_y in notes:
        print(f"{name}\t{test}\t{'|'.join(x)} {rule_x}\t{'|'.join(y)} {rule_y}")


if __name__ == "__main__":
    main()
