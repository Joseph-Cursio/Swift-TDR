"""NFR-15's sample from a corpus draw: one PR per repository, printed one per line as tab-separated
id, clone directory (the repository's database id), landed base, landed head, cutoff, order.

python3 -I Probes/CostStudy/nfr15/select.py [DRAW] [--corpus DIR]

Eligible: buildable per §16 M0 (both sides build, every side resolved per EX-10), a test target, at
most 20 touched tests (new, modified, expectation-rerecorded, dropped and silenced rows; NFR-15's
scope), and a head that was not resolved under EX-10's cutoff (it commits a Package.resolved or pins
nothing), so the cold reference builds the head with the pins revid's R11 uses. Per repository the
PR with the lowest SHA-256 of "nfr15|<id>" is taken; `order` alternates over that ranking
(`ref-first`, `revid-first`) so neither measurement always runs first.
"""

import collections
import hashlib
import json
import os
import sys

BUILT = ("builds", "builds-with-repair")
TOUCHED = ("new", "modified-structural", "modified-assertive", "modified-input",
           "expectation-rerecorded", "dropped", "silenced")


def main(argv):
    draw_name, corpus = "tuning-1", "docs/corpus"
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == "--corpus":
            corpus = args.pop(0)
        else:
            draw_name = arg
    directory = os.path.join(corpus, "draws", draw_name)
    with open(os.path.join(directory, "draw.json"), encoding="utf-8") as handle:
        draw = json.load(handle)
    with open(os.path.join(directory, "screen.json"), encoding="utf-8") as handle:
        screen = {p["id"]: p for p in json.load(handle)["prs"]}
    with open(os.path.join(directory, "build.json"), encoding="utf-8") as handle:
        build = {p["id"]: p for p in json.load(handle)["prs"]}
    clone = {r["name_with_owner"]: r["database_id"] for r in draw["repos"]}
    by_repo = collections.defaultdict(list)
    dropped = collections.Counter()
    for pr_id, entry in build.items():
        disclosures = entry["resolution_disclosures"]
        if entry["status"] not in BUILT:
            dropped["not built"] += 1
            continue
        if any("not applied" in d or "could not be met" in d for d in disclosures):
            dropped["cutoff not applied"] += 1
            continue
        if "no-test-target" in screen[pr_id]["strata"]:
            dropped["no test target"] += 1
            continue
        if sum(screen[pr_id]["classes"].get(c, 0) for c in TOUCHED) > 20:
            dropped["more than 20 touched tests"] += 1
            continue
        if any(d.startswith("head resolved: cutoff") for d in disclosures):
            dropped["head resolved under the cutoff"] += 1
            continue
        rank = hashlib.sha256(f"nfr15|{pr_id}".encode()).hexdigest()
        by_repo[pr_id.split("#", 1)[0]].append((rank, pr_id))
    chosen = sorted(min(candidates) for candidates in by_repo.values())
    eligible = sum(len(candidates) for candidates in by_repo.values())
    print(f"{len(build)} PRs; eligible {eligible} from {len(by_repo)} repositories; dropped, first rule that "
          f"applies: {', '.join(f'{k} {v}' for k, v in sorted(dropped.items()))}", file=sys.stderr)
    for index, (_, pr_id) in enumerate(chosen):
        entry = build[pr_id]
        repo = pr_id.split("#", 1)[0]
        order = "ref-first" if index % 2 == 0 else "revid-first"
        print("\t".join([pr_id, str(clone[repo]), entry["landed_base"], entry["landed_head"], entry["cutoff"], order]))


if __name__ == "__main__":
    main(sys.argv[1:])
