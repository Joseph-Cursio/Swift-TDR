"""Merges the labellers' forms into the corpus keys (docs/corpus/labelling-coordinator.md).

python3 -I Probes/Labelling/merge.py --draw DRAW --packets DIR [--forms DIR] [--pilot] [--exposed PILOT.tsv]
    [--corpus DIR] [--record RECORD]

--packets is packets.py's --out. The returned forms are read from <packets>/<L>/marks/va8-<L>.tsv and
<packets>/<L>/types/va7-<L>.tsv, or all four from --forms. The labellers' order is packets.py's
(coordinator/labellers): the first fills the _1 columns. The guide version is coordinator/version.

Prints, per judgement: raw agreement, Cohen's kappa with a 95 % bootstrap interval (2,000 resamples of PRs, fixed
seed), the confusion table and the minutes; then the same for VA-7's grouping (bug-fix and behaviour-change, feature,
refactor, the rest) and for each labeller's own curated verdict on the PRs VA-8 counts.

Adjudication forms: <packets>/adjudicator/marks/adjudicate-marks.tsv (beside the diffs; decided first, from them
alone) and <packets>/adjudicator/types/adjudicate-types.tsv (handed out once the first is back). One row per item the labellers marked differently or either marked `unclear`. A form already
there is read back first: its decisions are kept, an empty decision is pending, and an invalid one stops the run.

With --pilot nothing else is written, and a pilot guide version (v0.x) writes nothing else either. Otherwise it writes:
  - the draw's sheet.tsv: va7_pr_type_labeller_1, _2, va7_pr_type_adjudicated (the agreed type or the decision; empty
    while pending) and notes ("guide v1.0 | labellers A, B | pilot-exposed | 1: … | 2: … | adjudicator: …"), for
    the batch's PRs only, every other cell as it was;
  - docs/corpus/labelling/<draw>/commit-marks.tsv: pr, k, sha, mark_labeller_1, mark_labeller_2, mark_adjudicated,
    notes, guide_version, labellers; one row per commit, sorted by PR and k, `base-advance` for a step packets.py left
    out; rows of other PRs already there are kept.
--exposed names PRs (pilot.py's output, its pilot rows) whose labellers took part in their pilot: their notes say
`pilot-exposed`, so figures can be given with and without them. Run `swift run corpus sheet --draw DRAW` afterwards.
"""

import collections
import csv
import io
import os
import random
import re
import statistics
import sys

PR_TYPES = ["bug-fix", "feature", "behaviour-change", "refactor", "tests", "maintenance", "docs", "unclear"]
MARKS = ["structure", "behaviour", "tangled", "unclear"]
SPELLINGS = {"behavior": "behaviour", "behavior-change": "behaviour-change", "bugfix": "bug-fix", "bug fix": "bug-fix"}
GROUP = {"bug-fix": "in VA-7's share", "behaviour-change": "in VA-7's share", "feature": "feature",
         "refactor": "refactor"}
SHEET_KEYS = ["va7_pr_type_labeller_1", "va7_pr_type_labeller_2", "va7_pr_type_adjudicated", "notes"]
MARK_COLUMNS = ["pr", "k", "sha", "mark_labeller_1", "mark_labeller_2", "mark_adjudicated", "notes", "guide_version",
                "labellers"]
ADJUDICATION_COLUMNS = ["item", "label_1", "label_2", "notes_1", "notes_2", "decision", "decision_notes"]
TANGLED_K = 1


def text(path):
    """A file as a spreadsheet may save it: UTF-16 with a byte-order mark, or UTF-8 (a byte-order mark dropped)."""
    with open(path, "rb") as handle:
        data = handle.read()
    try:
        if data.startswith((b"\xff\xfe", b"\xfe\xff")):
            return data.decode("utf-16")
        return data.decode("utf-8-sig")
    except UnicodeDecodeError:
        sys.exit(f"{path} is not UTF-8 or UTF-16 text: save it again as UTF-8 tab-separated text")


def read(path):
    """A TSV as a spreadsheet writes it (quoted cells, "" for a quote), with rows of blank cells skipped."""
    rows = list(csv.DictReader(io.StringIO(text(path), newline=""), dialect="excel-tab"))
    return [{k: (v if isinstance(v, str) else "") for k, v in row.items() if k is not None} for row in rows
            if any(isinstance(v, str) and v.strip() for v in row.values())]


def write(path, columns, rows):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="") as handle:
        out = csv.writer(handle, dialect="excel-tab", lineterminator="\n")
        out.writerow(columns)
        out.writerows([clean(row.get(c, "")) for c in columns] for row in rows)


def clean(value):
    return re.sub(r"[\t\r\n]", " ", (value or "")).strip()


def label(value):
    value = clean(value).lower()
    return SPELLINGS.get(value, value)


def tsv(path):
    with open(path, encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE))


def kappa(pairs):
    n = len(pairs)
    agree = sum(a == b for a, b in pairs) / n
    first, second = collections.Counter(a for a, _ in pairs), collections.Counter(b for _, b in pairs)
    chance = sum(first[c] * second[c] for c in first) / (n * n)
    return agree, (None if chance == 1 else (agree - chance) / (1 - chance))


def bootstrap(clusters):
    """A 95 % percentile interval for kappa, resampling clusters (PRs) with a fixed seed."""
    generator, values = random.Random(20261217), []
    for _ in range(2000):
        sample = [pair for _ in clusters for pair in generator.choice(clusters)]
        value = kappa(sample)[1]
        if value is not None:
            values.append(value)
    if len(values) < 100:
        return None
    values.sort()
    return values[int(0.025 * len(values))], values[int(0.975 * len(values)) - 1]


def report(title, clusters, minutes=None, unit="PR"):
    print(f"## {title}\n")
    pairs = [pair for cluster in clusters for pair in cluster]
    if not pairs:
        print("No items.\n")
        return
    agree, value = kappa(pairs)
    interval = bootstrap(clusters)
    shown = "— (one category only)" if value is None else f"{value:.2f}" + (
        f" (95 % bootstrap {interval[0]:.2f} to {interval[1]:.2f})" if interval else " (too few items for an interval)")
    print(f"- Items: {len(pairs)} in {len(clusters)} {unit}s. Raw agreement: {agree:.0%}. Cohen's κ: {shown}.")
    for labeller, values in (minutes or {}).items():
        if values:
            print(f"- {labeller}: {sum(values)} minutes in all, median {statistics.median(values):g} per {unit} "
                  f"(n = {len(values)}).")
    used = sorted({c for pair in pairs for c in pair})
    print("\n| labeller 1 ↓ / labeller 2 → | " + " | ".join(used) + " |")
    print("|---|" + "---|" * len(used))
    table = collections.Counter(pairs)
    for a in used:
        print(f"| {a} | " + " | ".join(str(table[(a, b)] or "") for b in used) + " |")
    print()


def options(argv):
    names = {"--draw", "--packets", "--forms", "--corpus", "--record", "--exposed"}
    values, rest = {"pilot": False}, list(argv)
    while rest:
        arg = rest.pop(0)
        if arg == "--pilot":
            values["pilot"] = True
        elif arg in names and rest:
            values[arg[2:]] = rest.pop(0)
        else:
            sys.exit(__doc__.strip().splitlines()[2] + f"\nbad argument: {arg}")
    for required in ("draw", "packets"):
        if required not in values:
            sys.exit(f"--{required} is required")
    values.setdefault("corpus", "docs/corpus")
    values.setdefault("record", "Probes/CostStudy/sweep/results/record.tsv")
    return values


def load_forms(o, labellers, version, prs, key, problems):
    va7, va8 = {}, {}
    commits = set(key)
    for labeller in labellers:
        forms = o.get("forms")
        path7 = os.path.join(forms or os.path.join(o["packets"], labeller, "types"), f"va7-{labeller}.tsv")
        path8 = os.path.join(forms or os.path.join(o["packets"], labeller, "marks"), f"va8-{labeller}.tsv")
        va7[labeller], va8[labeller] = {}, {}
        for row in read(path7):
            pr, value = clean(row.get("pr")), label(row.get("pr_type"))
            where = f"{labeller}: {pr}"
            if pr in va7[labeller]:
                problems.append(f"{where}: listed twice")
            if value not in PR_TYPES:
                problems.append(f"{where}: pr_type {row.get('pr_type')!r} is not one of {', '.join(PR_TYPES)}")
            if not clean(row.get("minutes")).isdigit():
                problems.append(f"{where}: minutes {row.get('minutes')!r} is not a whole number")
            if value == "unclear" and not clean(row.get("notes")):
                problems.append(f"{where}: unclear without notes")
            if clean(row.get("guide_version")).lstrip("v") != version.lstrip("v"):
                print(f"warning: {where}: guide_version {row.get('guide_version')!r}, not {version}", file=sys.stderr)
            va7[labeller][pr] = dict(row, pr_type=value)
        for row in read(path8):
            item = (clean(row.get("packet")), clean(row.get("commit")))
            value, where = label(row.get("mark")), f"{labeller}: {item[0]} {item[1]}"
            if item in va8[labeller]:
                problems.append(f"{where}: listed twice")
            if value not in MARKS:
                problems.append(f"{where}: mark {row.get('mark')!r} is not one of {', '.join(MARKS)}")
            if value == "unclear" and not clean(row.get("notes")):
                problems.append(f"{where}: unclear without notes")
            if item[1].startswith("1-of-") and not clean(row.get("minutes")).isdigit():
                problems.append(f"{where}: minutes {row.get('minutes')!r} on a packet's first row is not a whole number")
            va8[labeller][item] = dict(row, mark=value)
        for what, items in (("PRs missing", prs - set(va7[labeller])), ("PRs not in this batch", set(va7[labeller]) - prs),
                            ("commits missing", commits - set(va8[labeller])),
                            ("commits not in the key", set(va8[labeller]) - commits)):
            if items:
                shown = sorted(" ".join(i) if isinstance(i, tuple) else i for i in items)
                problems.append(f"{labeller}: {what}: {', '.join(shown[:5])}" + (" …" if len(shown) > 5 else ""))
    return va7, va8


def open_items(pairs, rows, labellers):
    one, two = labellers
    found = collections.OrderedDict()
    for item in sorted(pairs):
        a, b = pairs[item]
        if a != b or "unclear" in (a, b):
            found[item] = (a, b, rows[one][item].get("notes", ""), rows[two][item].get("notes", ""))
    return found


def decisions(path, found, allowed, problems):
    """Decisions already in the adjudication form at path, which is then rewritten with them."""
    kept = {}
    if os.path.exists(path):
        for row in read(path):
            item, decision = clean(row.get("item")), label(row.get("decision"))
            if not decision:
                continue
            if decision not in allowed:
                problems.append(f"{path}: {item}: decision {row.get('decision')!r} is not one of {', '.join(allowed)}")
            elif item in found:
                kept[item] = (decision, row.get("decision_notes", ""))
            else:
                print(f"warning: {path}: {item} is decided but no longer open; dropped", file=sys.stderr)
    return kept


def notes(*parts):
    return " | ".join(f"{who} {clean(said)}".strip() for who, said in parts if clean(said))


def curated(marks):
    return "yes" if sum(m in ("tangled", "unclear") for m in marks) <= TANGLED_K else "no"


def main(argv):
    o = options(argv)
    coordinator = os.path.join(o["packets"], "coordinator")
    with open(os.path.join(coordinator, "version"), encoding="utf-8") as handle:
        version = handle.read().strip()
    with open(os.path.join(coordinator, "labellers"), encoding="utf-8") as handle:
        labellers = handle.read().strip().split(",")
    one, two = labellers
    key_rows = read(os.path.join(coordinator, "key.tsv"))
    key = {(r["packet"], r["commit"]): r for r in key_rows if r["commit"] != "base-advance"}
    skipped = [r for r in key_rows if r["commit"] == "base-advance"]
    prs = {r["pr"] for r in read(os.path.join(coordinator, "prs.tsv"))}
    problems = []
    va7, va8 = load_forms(o, labellers, version, prs, key, problems)
    if problems:
        sys.exit("\n".join(["the forms do not read:"] + problems))

    pairs7 = {pr: (va7[one][pr]["pr_type"], va7[two][pr]["pr_type"]) for pr in prs}
    pairs8 = {f"{k[0]} {k[1]}": (va8[one][k]["mark"], va8[two][k]["mark"]) for k in key}
    rows8 = {n: {f"{k[0]} {k[1]}": r for k, r in va8[n].items()} for n in labellers}
    adjudicator = os.path.join(o["packets"], "adjudicator")
    open8, open7 = open_items(pairs8, rows8, labellers), open_items(pairs7, va7, labellers)
    path8 = os.path.join(adjudicator, "marks", "adjudicate-marks.tsv")
    path7 = os.path.join(adjudicator, "types", "adjudicate-types.tsv")
    decided8, decided7 = decisions(path8, open8, MARKS, problems), decisions(path7, open7, PR_TYPES, problems)
    if problems:
        sys.exit("\n".join(["the adjudication does not read:"] + problems))
    for path, found, decided in ((path8, open8, decided8), (path7, open7, decided7)):
        write(path, ADJUDICATION_COLUMNS,
              [dict(item=item, label_1=a, label_2=b, notes_1=n1, notes_2=n2, decision=decided.get(item, ("", ""))[0],
                    decision_notes=decided.get(item, ("", ""))[1]) for item, (a, b, n1, n2) in found.items()])

    print(f"# Agreement, guide {version}, labellers {one} (1) and {two} (2)\n")
    by_packet = collections.defaultdict(list)
    for packet, commit in sorted(key):
        by_packet[packet].append(pairs8[f"{packet} {commit}"])
    minutes7 = {n: [int(clean(r["minutes"])) for r in va7[n].values()] for n in labellers}
    minutes8 = {n: [int(clean(r["minutes"])) for k, r in va8[n].items() if k[1].startswith("1-of-")] for n in labellers}
    report("PR type (VA-7)", [[p] for p in pairs7.values()], minutes7)
    report("PR type, VA-7's grouping", [[(GROUP.get(a, "outside"), GROUP.get(b, "outside"))] for a, b in pairs7.values()])
    report("Commit marks (VA-8)", list(by_packet.values()), minutes8, unit="packet")
    record = {r["id"]: r for r in tsv(o["record"])}

    def counts(pr):
        r = record.get(pr)
        return r and r["walked"] in ("cost", "build") and r["buildable"] and sum(map(int, r["buildable"].split("+"))) >= 2

    verdicts = []
    for pr in sorted({r["pr"] for r in key.values() if counts(r["pr"])}):
        items = [f"{p} {c}" for (p, c), r in key.items() if r["pr"] == pr]
        verdicts.append([(curated([pairs8[i][0] for i in items]), curated([pairs8[i][1] for i in items]))])
    report(f"Curated (at most {TANGLED_K} tangled or unclear), each labeller's own marks, PRs VA-8 counts", verdicts)
    pending8, pending7 = len(open8) - len(decided8), len(open7) - len(decided7)
    print(f"Open for the adjudicator: {len(open8)} commit marks ({pending8} pending), {len(open7)} PR types "
          f"({pending7} pending). Marks first: {path8}, then {path7}.\n")
    if o["pilot"] or version.startswith("v0."):
        print("The keys were not written (" + ("--pilot" if o["pilot"] else f"guide {version} is a pilot version")
              + ").", file=sys.stderr)
        return

    exposed = {r["pr"] for r in tsv(o["exposed"]) if r["role"] == "pilot"} if o.get("exposed") else set()

    def final(item, a, found, decided):
        return decided[item][0] if item in decided else ("" if item in found else a)

    def header(pr):
        return [("guide", version), ("labellers", f"{one}, {two}"), ("", "pilot-exposed" if pr in exposed else "")]

    sheet_path = os.path.join(o["corpus"], "draws", o["draw"], "sheet.tsv")
    records = list(csv.reader(io.StringIO(text(sheet_path), newline=""), dialect="excel-tab"))
    head, rows = records[0], records[1:]
    absent = [c for c in ["pr"] + SHEET_KEYS if c not in head]
    if absent:
        sys.exit(f"{sheet_path} has no {', '.join(absent)} column: regenerate it with `swift run corpus sheet`")
    at = {c: head.index(c) for c in ["pr"] + SHEET_KEYS}
    unknown = prs - {row[at["pr"]] for row in rows}
    if unknown:
        sys.exit(f"PRs the sheet does not have: {', '.join(sorted(unknown))}")
    for row in rows:
        pr = row[at["pr"]]
        if pr not in prs:
            continue
        row += [""] * (len(head) - len(row))
        a, b = pairs7[pr]
        said = notes(*header(pr), ("1:", va7[one][pr].get("notes")), ("2:", va7[two][pr].get("notes")),
                     ("adjudicator:", decided7.get(pr, ("", ""))[1]))
        for column, value in zip(SHEET_KEYS, [a, b, final(pr, a, open7, decided7), said]):
            row[at[column]] = clean(value)
    with open(sheet_path, "w", encoding="utf-8", newline="") as handle:
        csv.writer(handle, dialect="excel-tab", lineterminator="\n").writerows([head] + rows)

    marks_path = os.path.join(o["corpus"], "labelling", o["draw"], "commit-marks.tsv")
    kept = [r for r in read(marks_path) if r["pr"] not in prs] if os.path.exists(marks_path) else []
    for (packet, commit), r in key.items():
        item = f"{packet} {commit}"
        a, _ = pairs8[item]
        said = notes(*header(r["pr"]), ("1:", rows8[one][item].get("notes")), ("2:", rows8[two][item].get("notes")),
                     ("adjudicator:", decided8.get(item, ("", ""))[1]))
        kept.append(dict(pr=r["pr"], k=r["k"], sha=r["sha"], mark_labeller_1=a, mark_labeller_2=pairs8[item][1],
                         mark_adjudicated=final(item, a, open8, decided8), notes=said, guide_version=version,
                         labellers=f"{one},{two}"))
    for r in skipped:
        kept.append(dict(pr=r["pr"], k=r["k"], sha=r["sha"], mark_adjudicated="base-advance", guide_version=version,
                         notes="left out of the packet as CM-4's base advance", labellers=f"{one},{two}"))
    write(marks_path, MARK_COLUMNS, sorted(kept, key=lambda r: (r["pr"], int(r["k"]))))
    print(f"Wrote {sheet_path} and {marks_path}; {pending8 + pending7} item(s) wait for the adjudicator. "
          f"Run `swift run corpus sheet --draw {o['draw']}`.", file=sys.stderr)


if __name__ == "__main__":
    main(sys.argv[1:])
