"""Labeller packets for a corpus draw (docs/corpus/labelling-coordinator.md).

python3 -I Probes/Labelling/packets.py --draw DRAW --clones DIR --prs PILOT.tsv|all --labellers L1,L2 --out DIR
    [--exclude PILOT.tsv] [--base-advance PR:K,...] [--commits all|qualifying] [--corpus DIR] [--history HISTORY]
    [--record RECORD]

Reads git objects only: it never checks out a commit and never runs anything from a clone, so it runs on the host.
Writes, under --out (which must not exist yet, and must be outside every git work tree):
  <L>/marks/va8-<L>.tsv        phase 1, the commit-marks form: packet, commit, guide_version, and the empty
                               mark, minutes, notes
  <L>/marks/commits/<packet>/<i>-of-<n>.diff
                               each own commit's diff against its first parent, 1 the oldest. Git's metadata is
                               left out (message, author, date, commit and blob ids); file contents are not
  <L>/types/va7-<L>.tsv        phase 2, the PR-type form: pr, url, guide_version, and the empty pr_type, minutes,
                               notes. Handed out only once that labeller's phase-1 form is back
  adjudicator/marks/commits/   the same diffs, for the adjudicator (merge.py adds adjudicator/marks/adjudicate-marks.tsv
                               and, handed out only once that is back, adjudicator/types/adjudicate-types.tsv)
  coordinator/key.tsv          packet, commit, pr, k, sha, parent: which commit each diff is (commit
                               `base-advance` for a step --base-advance left out). Never handed out
  coordinator/prs.tsv          the batch's PRs; coordinator/version the guide version; coordinator/salt

--prs takes pilot.py's output (its `pilot` rows) or `all` (every drawn PR); --exclude leaves out the `pilot` rows of
another pilot.py output, for the labellers who took part in that pilot. A PR gets a commit packet when it has at
least 2 own commits (history.py's reviewable steps: first-parent commits and merges that change the tree, not
base-advance merges, not fixups). --commits qualifying limits packets to the PRs VA-8's curated share counts; the
default, all, does not, so which PRs get a packet says nothing about revid's builds. --base-advance leaves out merge
steps the coordinator judged to be CM-4's (history.py tests only the landed base). A PR with a fixup step is refused:
CM-5's folding is not implemented here. PRs named in the guide's worked examples are left out, with a note.

Packet names are `p` and 9 hex digits of a salted SHA-256, so a spreadsheet never reads one as a number. Each
labeller's rows are in their own order (SHA-256 of salt, labeller and PR); commits keep their order in a packet.
"""

import csv
import hashlib
import json
import os
import re
import secrets
import shutil
import subprocess
import sys

GIT_ENV = {"GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1", "GIT_ATTR_NOSYSTEM": "1",
           "GIT_NO_REPLACE_OBJECTS": "1", "GIT_TERMINAL_PROMPT": "0", "LC_ALL": "C",
           "PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": "/var/empty"}
EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
BINARY = re.compile(r"\.(png|jpe?g|gif|heic|webp|ico|icns|pdf|car|ttf|otf|woff2?|zip|gz|tar|mp3|m4a|wav|mov|mp4|"
                    r"sqlite|db|mlmodel|a|dylib|so|o|bin|dat)$", re.IGNORECASE)
VA7_COLUMNS = ["pr", "url", "guide_version", "pr_type", "minutes", "notes"]
VA8_COLUMNS = ["packet", "commit", "guide_version", "mark", "minutes", "notes"]
KEY_COLUMNS = ["packet", "commit", "pr", "k", "sha", "parent"]
GUIDE = "docs/corpus/labelling-guide.md"
# The guide's worked examples: never labelled as data, whatever draw takes them.
EXAMPLE_PRS = {
    "apple/swift-argument-parser#961", "apple/swift-log#522", "pointfreeco/swift-case-paths#248",
    "pointfreeco/swift-custom-dump#170", "apple/swift-algorithms#246", "apple/swift-system#367",
    "apple/swift-async-algorithms#451",
}


def tsv(path):
    with open(path, encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE))


def write(path, columns, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="") as handle:
        out = csv.writer(handle, dialect="excel-tab", lineterminator="\n")
        out.writerow(columns)
        out.writerows(rows)


def reviewable(step):
    return step["kind"] in ("commit", "merge") and step["tree"] == "changed" and "fixup" not in step["marks"]


def qualifies(record_row):
    value = record_row["buildable"]
    return record_row["walked"] in ("cost", "build") and value and sum(map(int, value.split("+"))) >= 2


def guide_version():
    with open(GUIDE, encoding="utf-8") as handle:
        found = re.search(r"Guide version \*\*(v[0-9]+\.[0-9]+)", handle.read())
    if not found:
        sys.exit(f"no 'Guide version **v<major>.<minor>' line in {GUIDE}")
    return found.group(1)


def git(clone, *arguments):
    command = ["git", "-C", clone, "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", *arguments]
    return subprocess.run(command, env=GIT_ENV, capture_output=True, check=False)


def check_git():
    found = re.search(rb"(\d+)\.(\d+)", subprocess.run(["git", "--version"], env=GIT_ENV, capture_output=True,
                                                       check=False).stdout)
    if not found or (int(found.group(1)), int(found.group(2))) < (2, 42):
        sys.exit("git 2.42 or later is needed (--attr-source keeps a clone's .gitattributes out of the diffs)")


def diff(clone, parent, sha):
    """The commit's diff against its first parent: no blob ids, no attributes from the clone's work tree."""
    result = git(clone, f"--attr-source={EMPTY_TREE}", "diff", "--no-color", "--no-ext-diff", "--no-textconv",
                 "--find-renames=30%", "--submodule=short", "--src-prefix=a/", "--dst-prefix=b/", parent, sha, "--")
    if result.returncode != 0:
        sys.exit(f"git diff {parent[:12]} {sha[:12]} in {clone}: {result.stderr.decode(errors='replace').strip()}")
    lines = result.stdout.decode("utf-8", errors="replace").splitlines(keepends=True)
    return "".join(line for line in lines if not line.startswith("index "))


def inside_repository(path):
    """Whether path (or its nearest existing ancestor) is in a git work tree or a git directory."""
    existing = path
    while not os.path.isdir(existing):
        existing = os.path.dirname(existing)
    result = subprocess.run(["git", "-C", existing, "rev-parse", "--is-inside-work-tree", "--is-inside-git-dir"],
                            env=GIT_ENV, capture_output=True, check=False)
    if result.returncode != 0:
        return b"not a git repository" not in result.stderr
    return b"true" in result.stdout


def options(argv):
    names = {"--draw", "--clones", "--prs", "--labellers", "--out", "--commits", "--corpus", "--history", "--record",
             "--base-advance", "--exclude"}
    values, rest = {}, list(argv)
    while rest:
        arg = rest.pop(0)
        if arg not in names or not rest:
            sys.exit(__doc__.strip().splitlines()[2] + f"\nbad argument: {arg}")
        values[arg[2:]] = rest.pop(0)
    for required in ("draw", "clones", "prs", "labellers", "out"):
        if required not in values:
            sys.exit(f"--{required} is required")
    values.setdefault("commits", "all")
    values.setdefault("corpus", "docs/corpus")
    values.setdefault("history", f"Probes/CostStudy/sweep/history-{values['draw']}.tsv")
    values.setdefault("record", "Probes/CostStudy/sweep/results/record.tsv")
    if values["commits"] not in ("qualifying", "all"):
        sys.exit("--commits takes all or qualifying")
    return values


def main(argv):
    o = options(argv)
    check_git()
    labellers = [name.strip() for name in o["labellers"].split(",")]
    if len(labellers) != 2 or len(set(labellers)) != 2 or not all(re.fullmatch(r"[A-Za-z0-9_-]+", n) for n in labellers):
        sys.exit("--labellers takes two different names of letters, digits, _ and -")
    if set(labellers) & {"adjudicator", "coordinator"}:
        sys.exit("a labeller cannot be called adjudicator or coordinator")
    out = os.path.abspath(o["out"])
    if os.path.exists(out):
        sys.exit(f"{out} exists: packets are written once, into a new directory")
    if inside_repository(out):
        sys.exit(f"{out} is inside a git repository: packets hold third-party code and stay outside repositories")
    directory = os.path.join(o["corpus"], "draws", o["draw"])
    sheet = {row["pr"]: row for row in tsv(os.path.join(directory, "sheet.tsv"))}
    record = {row["id"]: row for row in tsv(o["record"])}
    history = {}
    for step in tsv(o["history"]):
        history.setdefault(step["id"], []).append(step)
    with open(os.path.join(directory, "draw.json"), encoding="utf-8") as handle:
        drawn = json.load(handle)
    clone_of = {r["name_with_owner"]: str(r["database_id"]) for r in drawn["repos"]}
    if o["prs"] == "all":
        chosen = [p["id"] for p in drawn["prs"]]
    else:
        chosen = [row["pr"] for row in tsv(o["prs"]) if row["role"] == "pilot"]
    if "exclude" in o:
        excluded = {row["pr"] for row in tsv(o["exclude"]) if row["role"] == "pilot"}
        chosen = [pr for pr in chosen if pr not in excluded]
    unknown = [pr for pr in chosen if pr not in sheet or pr not in history or pr not in record]
    if unknown:
        sys.exit(f"not in the draw's sheet, history or record: {', '.join(unknown)}")
    examples = sorted(set(chosen) & EXAMPLE_PRS)
    if examples:
        print(f"left out, named in the guide's worked examples: {', '.join(examples)}", file=sys.stderr)
        chosen = [pr for pr in chosen if pr not in EXAMPLE_PRS]
    skipped = set()
    for item in filter(None, o.get("base-advance", "").split(",")):
        pr, _, k = item.rpartition(":")
        steps = {s["k"]: s for s in history.get(pr, [])}
        if k not in steps or steps[k]["kind"] != "merge":
            sys.exit(f"--base-advance {item}: no merge step {k} in {pr}'s history")
        skipped.add((pr, k))
    version, salt = guide_version(), secrets.token_hex(16)

    def hashed(*parts):
        return hashlib.sha256("|".join([salt, *parts]).encode()).hexdigest()

    packets, key = [], []
    for pr in chosen:
        if any("fixup" in s["marks"] for s in history[pr]):
            sys.exit(f"{pr} has a fixup commit: CM-5's folding is not implemented in packets.py")
        steps = [s for s in history[pr] if reviewable(s)]
        key += [["", "base-advance", pr, s["k"], s["sha"], s["parent"]] for s in steps if (pr, s["k"]) in skipped]
        steps = [s for s in steps if (pr, s["k"]) not in skipped]
        if len(steps) < 2 or (o["commits"] == "qualifying" and not qualifies(record[pr])):
            continue
        packet = "p" + hashed("packet", pr)[:9]
        clone = os.path.join(o["clones"], clone_of[pr.split("#", 1)[0]])
        if not os.path.isdir(clone):
            sys.exit(f"no clone for {pr} at {clone}")
        diffs = []
        for i, step in enumerate(steps, 1):
            name = f"{i}-of-{len(steps)}"
            text = diff(clone, step["parent"], step["sha"])
            binary = [line for line in text.splitlines()
                      if line.startswith("Binary files") and not BINARY.search(line.rsplit(" differ", 1)[0])]
            for line in binary:
                print(f"check: {pr} {name}: a file that may be text reads as binary: {line}", file=sys.stderr)
            diffs.append((name, text))
            key.append([packet, name, pr, step["k"], step["sha"], step["parent"]])
        packets.append((pr, packet, diffs))
    merges = [(pr, s["k"]) for pr, _, _ in packets for s in history[pr]
              if s["kind"] == "merge" and reviewable(s) and (pr, s["k"]) not in skipped]
    for pr, k in merges:
        print(f"check: {pr} step {k} is a merge; if it only brings in the base branch (CM-4), make the packets "
              f"again with --base-advance {pr}:{k}", file=sys.stderr)

    def write_diffs(base):
        for _, packet, diffs in packets:
            for name, text in diffs:
                path = os.path.join(base, packet, f"{name}.diff")
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8", newline="") as handle:
                    handle.write(text)

    for labeller in labellers:
        base = os.path.join(out, labeller)
        rows = [[pr, sheet[pr]["url"], version, "", "", ""] for pr in sorted(chosen, key=lambda p: hashed(labeller, "va7", p))]
        write(os.path.join(base, "types", f"va7-{labeller}.tsv"), VA7_COLUMNS, rows)
        marks = [[packet, name, version, "", "", ""]
                 for _, packet, diffs in sorted(packets, key=lambda p: hashed(labeller, "va8", p[0])) for name, _ in diffs]
        write(os.path.join(base, "marks", f"va8-{labeller}.tsv"), VA8_COLUMNS, marks)
        write_diffs(os.path.join(base, "marks", "commits"))
    write_diffs(os.path.join(out, "adjudicator", "marks", "commits"))
    coordinator = os.path.join(out, "coordinator")
    write(os.path.join(coordinator, "key.tsv"), KEY_COLUMNS, sorted(key, key=lambda r: (r[2], int(r[3]))))
    write(os.path.join(coordinator, "prs.tsv"), ["pr"], [[pr] for pr in sorted(chosen)])
    for name, value in (("version", version), ("salt", salt), ("labellers", ",".join(labellers))):
        with open(os.path.join(coordinator, name), "w", encoding="utf-8") as handle:
            handle.write(value + "\n")
    shutil.copy(GUIDE, os.path.join(out, "labelling-guide.md"))
    commits = sum(len(d) for _, _, d in packets)
    print(f"{len(chosen)} PRs, {len(packets)} commit packets ({commits} commits), guide {version}. Phase 1: hand out "
          f"<L>/marks/ and labelling-guide.md; phase 2, once <L>'s va8 form is back: <L>/types/. Keep coordinator/.",
          file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1:])
