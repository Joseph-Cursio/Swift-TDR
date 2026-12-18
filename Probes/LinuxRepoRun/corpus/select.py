"""SW-26 on corpus PRs: which tuning-1 PRs run on Linux and macOS, printed as a TSV.

python3 -I Probes/LinuxRepoRun/corpus/select.py DRAW [--corpus DIR] > Probes/LinuxRepoRun/corpus/sample-DRAW.tsv

Eligible, as for the coverage study's corpus half (Probes/CostStudy/coverage/corpus-select.py): build.json's status
`builds` (both landed sides build on macOS with no repair), a test target (the sheet's strata do not say
no-test-target) and at least one row to compare (its classes are not empty). Every eligible PR runs, less those of
apple/swift-homomorphic-encryption: SW-20's case, whose debug-built tests time out and one of whose PRs takes hours
(docs/m0-measurements.md, "SW-20's watchdog on a real package").

Order: ascending SHA-256 of "<draw seed>|linux|<repository database id>|<number>" (RankHash's seed|purpose|identity
form, with its own purpose), so a run stopped part way has covered a sample of repositories, not the first few.

Columns: id, clone (the repository's database id, the clone's directory name), base and head (the landed pair
`corpus build` ran), cutoff (EX-10, the merged day, as `corpus build`), label (the report's file name) and rank.
"""

import csv
import hashlib
import json
import os
import re
import sys

LEFT_OUT = {"apple/swift-homomorphic-encryption"}


def main(argv):
    rest, draw, corpus = list(argv), None, "docs/corpus"
    while rest:
        arg = rest.pop(0)
        if arg == "--corpus" and rest:
            corpus = rest.pop(0)
        elif draw is None and not arg.startswith("-"):
            draw = arg
        else:
            sys.exit(f"unexpected argument: {arg}\n" + __doc__.strip().splitlines()[2])
    if draw is None:
        sys.exit(__doc__.strip().splitlines()[2])
    directory = os.path.join(corpus, "draws", draw)
    with open(os.path.join(directory, "draw.json"), encoding="utf-8") as handle:
        drawn = json.load(handle)
    with open(os.path.join(directory, "build.json"), encoding="utf-8") as handle:
        built = {entry["id"]: entry for entry in json.load(handle)["prs"]}
    with open(os.path.join(directory, "sheet.tsv"), encoding="utf-8", newline="") as handle:
        sheet = {row["pr"]: row for row in csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE)}

    def eligible(pr):
        row, entry = sheet[pr["id"]], built[pr["id"]]
        return (entry["status"] == "builds" and "no-test-target" not in row["strata"].split(",") and row["classes"]
                and pr["id"].split("#", 1)[0] not in LEFT_OUT)

    def rank(pr):
        return hashlib.sha256(f"{drawn['seed']}|linux|{pr['database_id']}|{pr['number']}".encode()).hexdigest()

    print("\t".join(["id", "clone", "base", "head", "cutoff", "label", "rank"]))
    for pr in sorted(filter(eligible, drawn["prs"]), key=rank):
        entry = built[pr["id"]]
        label = re.sub(r"[^A-Za-z0-9_.]", "_", pr["id"].split("#", 1)[0]) + f"-{pr['number']}"
        print("\t".join([pr["id"], str(pr["database_id"]), entry["landed_base"], entry["landed_head"],
                         entry["cutoff"], label, rank(pr)]))


if __name__ == "__main__":
    main(sys.argv[1:])
