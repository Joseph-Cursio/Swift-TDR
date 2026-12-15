"""VA-8's static history profile: every drawn PR's own commits, read from the PR branch.

python3 -I Probes/CostStudy/sweep/history.py CLONES REVID [DRAW] [--corpus DIR] > history-tuning-1.tsv

Reads git objects only (rev-list, cat-file, diff-tree) and runs `REVID classify` on each commit's window,
which reads committed trees and builds nothing (NFR-4), so it can run on the host.

The history is `git rev-list --first-parent` from the reviewed head (the PR branch's last commit, never
the landed merge) down to what the landed base already holds. The first line of a PR is its anchor, the
first listed commit's first parent (k = 0). Columns, tab-separated:

  id         the PR
  k          the step, oldest first; 0 is the anchor
  kind       anchor | commit | base-advance (a merge whose other parents the landed base holds, CM-4) |
             merge (any other merge)
  sha, parent
  marks      fixup (a fixup!/squash!/amend! subject, CM-5), revert (a `Revert "` subject), comma-separated
  tree       changed | same (CM-2 skips a commit with an unchanged tree)
  paths      revid's path classes of the window's changed paths, as class:count, comma-separated
  moved      rows of the window that are not `unchanged` (a hybrid runs when there is one, E88)
  touched    of those, NFR-15's: new, modified, expectation-rerecorded, dropped, silenced
  channels   the frameworks of the commit's own tests (swift-testing, xctest), comma-separated
  tests      the commit's own test rows
  error      why classify failed, when it did
"""

import collections
import json
import os
import re
import subprocess
import sys

TOUCHED = ("new", "modified-structural", "modified-assertive", "modified-input",
           "expectation-rerecorded", "dropped", "silenced")
FOLD = re.compile(r"^(fixup|squash|amend)! ")


def git(clone, *arguments, check=True):
    done = subprocess.run(["git", "-C", clone, "-c", "core.hooksPath=/dev/null", *arguments],
                          capture_output=True, text=True, errors="replace",
                          env={**os.environ, "LC_ALL": "C", "GIT_NO_LAZY_FETCH": "1"})
    if check and done.returncode != 0:
        raise RuntimeError(f"git {arguments[0]}: {done.stderr.strip()[:200]}")
    return done


def classify(revid, config, clone, base, head):
    """(path classes, moved rows, touched rows, head channels, head tests, error)."""
    done = subprocess.run([revid, "classify", "--package-path", clone, "--base", base, "--head", head,
                           "--format", "json", "--config", config], capture_output=True, text=True, errors="replace")
    if done.returncode != 0:
        return "", "", "", "", "", " ".join(done.stderr.split())[:160] or f"exit {done.returncode}"
    result = json.loads(done.stdout)["result"]
    paths = collections.Counter(p["pathClass"] for p in result["changedPaths"])
    rows = result["rows"]
    own = [r for r in rows if r.get("headKey")]
    return (",".join(f"{k}:{v}" for k, v in sorted(paths.items())),
            sum(r["class"] != "unchanged" for r in rows), sum(r["class"] in TOUCHED for r in rows),
            ",".join(sorted({r["framework"] for r in own})), len(own), "")


def steps(clone, landed_base, head):
    listed = git(clone, "rev-list", "--first-parent", "--reverse", "--parents", head, f"^{landed_base}").stdout
    return [line.split() for line in listed.splitlines()]


def kind(clone, parents, landed_base):
    if len(parents) < 2:
        return "commit"
    held = all(git(clone, "merge-base", "--is-ancestor", p, landed_base, check=False).returncode == 0
               for p in parents[1:])
    return "base-advance" if held else "merge"


def main(argv):
    clones, revid, rest = argv[0], argv[1], list(argv[2:])
    draw, corpus = "tuning-1", "docs/corpus"
    while rest:
        arg = rest.pop(0)
        if arg == "--corpus":
            corpus = rest.pop(0)
        else:
            draw = arg
    directory = os.path.join(corpus, "draws", draw)
    config = os.path.join(corpus, "revid.yml")
    drawn = json.load(open(os.path.join(directory, "draw.json"), encoding="utf-8"))
    screen = json.load(open(os.path.join(directory, "screen.json"), encoding="utf-8"))["prs"]
    clone_id = {r["name_with_owner"]: r["database_id"] for r in drawn["repos"]}
    print("\t".join(["id", "k", "kind", "sha", "parent", "marks", "tree", "paths", "moved", "touched",
                     "channels", "tests", "error"]))
    for pr in sorted(screen, key=lambda p: p["id"]):
        clone = os.path.join(clones, str(clone_id[pr["id"].split("#", 1)[0]]))
        try:
            listed = steps(clone, pr["landed_base"], pr["reviewed_head"])
        except RuntimeError as error:
            print("\t".join([pr["id"], "", "error", "", "", "", "", "", "", "", "", "", str(error)]))
            continue
        if not listed or len(listed[0]) < 2:
            print("\t".join([pr["id"], "", "error", "", "", "", "", "", "", "", "", "",
                             "no commit of its own" if not listed else "a root commit"]))
            continue
        anchor = listed[0][1]
        _, _, _, channels, tests, error = classify(revid, config, clone, anchor, anchor)
        print("\t".join(map(str, [pr["id"], 0, "anchor", anchor, "", "", "", "", "", "", channels, tests, error])))
        for k, (sha, *parents) in enumerate(listed, 1):
            subject = git(clone, "show", "-s", "--format=%s", sha).stdout.strip()
            marks = [m for m, on in (("fixup", FOLD.match(subject)), ("revert", subject.startswith('Revert "'))) if on]
            same = git(clone, "rev-parse", f"{sha}^{{tree}}").stdout == git(clone, "rev-parse", f"{parents[0]}^{{tree}}").stdout
            paths, moved, touched, channels, tests, error = classify(revid, config, clone, parents[0], sha)
            print("\t".join(map(str, [pr["id"], k, kind(clone, parents, pr["landed_base"]), sha, parents[0], ",".join(marks),
                                      "same" if same else "changed", paths, moved, touched, channels, tests, error])))
        sys.stdout.flush()


if __name__ == "__main__":
    main(sys.argv[1:])
