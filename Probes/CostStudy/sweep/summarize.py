"""VA-8's cost table from guest.sh's results.

python3 -I Probes/CostStudy/sweep/summarize.py HISTORY SAMPLE OUT RECORD [DRAW] [--corpus DIR] [--marks MARKS] > va8.md

HISTORY and SAMPLE are history.py's and select.py's outputs, OUT the directory guest.sh filled (its <n>.json and
<n>-w<k>.json may be gathered in one reports.jsonl, as in results/: each line the report with its `name`). RECORD is
written: one line per drawn PR. Its `curated` column is empty unless MARKS, the labellers' commit-marks.tsv
(docs/corpus/labelling-coordinator.md), is given: then a PR with at least 2 buildable commits whose own commits all
have an adjudicated mark reads `yes` when at most TANGLED_K of them are marked tangled or unclear (VA-8's second
bullet, CM-3's k, E118), else `no`; a PR with a commit still unmarked stays empty. A step marked `base-advance` (left
out as CM-4's) is not counted, and marks made under a pilot guide version (v0.x) are never read. The table then
gains the curated share: VA-8's figure, over the PRs with at least 2 buildable commits (again without the PRs whose
notes say pilot-exposed, when there are any).

The sweep (CM-18) of one PR, in seconds:
  anchor    checkout, resolution, cold build and tests of the commit before the PR's first. The resolution is R00's
            in the PR-level run when it booked one (EX-10's cutoff included), else the walk's
  builds    each commit's checkout and incremental build (repair builds included), and R11's resolution once when
            the pins came from EX-10's cutoff and a commit changes the manifest (guest.sh copied those pins);
            the per-commit figures leave that one-time resolution out
  tests     each commit's own tests
  hybrids   per tier 2 window, R01 and R10 without their repeats, and what R00 and R11 do for them (swap,
            rebuild, selection runs)
  repeats   EX-5's repeats in every arm of every window, tier 0 windows included (a flaky test that reads
            differently at both ends of a window is repeated there, whatever the commit touched)
  reruns    EX-9's reruns: R11's per window, R00's beyond the previous commit's R11, R00's of the PR-level
            run for the anchor (none when R00 is another tree, as below)
  other     classification and findings per reviewable commit (its window's, else the PR-level run's), and
            the PR-level run's unattributed time once
  process   revid's own time around a test process, which guest.sh's walk does not spend (at 387be53
            mostly E109's five `security` commands, each under the supervisor; one script since #29): the study's median of (the PR-level arm's
            tests - the walk's) over the anchor with R00 and the last commit with R11, by framework, times
            the walk's test runs. "As walked" figures leave it out. "Left out on both sides" takes the same
            median off every test process of the sweep and of the PR-level run, hybrids, repeats and reruns too.
A window's R00 and the previous window's R11 are the same tree (CM-2 runs it once), and each repeated its own
flipped rows. The sweep charges both; "repeats shared" charges R00's only beyond the previous R11's. The PRD does
not say which a sweep would do, and shared is a lower bound: the two may have repeated different rows.
  supervision  revid's own time around a build, which the walk does not spend either: for the anchor the study's
            median of (R00's build - the walk's, and its resolution when revid booked none), which holds one
            `--show-bin-path` query; for every other build SUPERVISION, a supervised `/usr/bin/true` (setup/)
Both comparisons with R00 leave out the PRs whose base is not the anchor (a base-advance merge, CM-4).
Ratio: sweep / the wall clock of the PR-level tier 2 run. "With the PR view": the sweep plus the PR-level
run's hybrids, repeats, classification and findings, over the same wall clock: both views from one set of pure arms.
The sweep already holds the PR's last commit, and its base unless a base-advance merge moved it (then R00 is added). Medians are statistics.median, p90 by nearest rank, as docs/m0-measurements.md.
"""

import collections
import csv
import json
import math
import os
import statistics
import sys

SUPERVISION = 0.68  # seconds: the median of true-supervised in setup/alone.tsv
TANGLED_K = 1  # CM-3's illustrative k, applied to labeller marks (VA-8)


def rows(path, names=None):
    with open(path, encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle, names, delimiter="\t", quoting=csv.QUOTE_NONE))


def load_reports(out):
    """guest.sh's report summaries by name (<n>, <n>-w<k>)."""
    gathered = os.path.join(out, "reports.jsonl")
    if os.path.exists(gathered):
        return {r["name"]: r for r in map(json.loads, open(gathered, encoding="utf-8"))}
    return {name[:-5]: json.load(open(os.path.join(out, name), encoding="utf-8"))
            for name in os.listdir(out) if name.endswith(".json")}


def reviewable(step):
    return step["kind"] in ("commit", "merge") and step["tree"] == "changed" and "fixup" not in step["marks"]


def curate(record, history, marks_path):
    """Fills record's `curated` from the adjudicated commit marks (see the docstring)."""
    marks, exposed = collections.defaultdict(dict), set()
    with open(marks_path, encoding="utf-8-sig", newline="") as handle:
        for line in csv.DictReader(handle, dialect="excel-tab"):
            if line["guide_version"].startswith("v0."):
                sys.exit(f"{marks_path}: {line['pr']} step {line['k']} was marked under pilot guide {line['guide_version']}")
            marks[line["pr"]][line["k"]] = line["mark_adjudicated"].strip()
            if "pilot-exposed" in line["notes"]:
                exposed.add(line["pr"])
    for line in record:
        if line["walked"] not in ("cost", "build") or sum(map(int, str(line["buildable"]).split("+"))) < 2:
            continue
        own = [marks[line["id"]].get(step["k"], "") for step in history[line["id"]] if reviewable(step)]
        own = [mark for mark in own if mark != "base-advance"]
        if own and all(own):
            line["curated"] = "yes" if sum(m in ("tangled", "unclear") for m in own) <= TANGLED_K else "no"
    return exposed


def nearest_rank(values, q):
    return sorted(values)[max(0, math.ceil(q * len(values)) - 1)]


def spread(values, form="{:.2f}×"):
    if not values:
        return "—"
    show = form.format
    return f"median {show(statistics.median(values))}, p90 {show(nearest_rank(values, 0.9))}, " \
           f"range {show(min(values))}–{show(max(values))} (n = {len(values)})"


def arms(report):
    return {a["arm"]: a for a in report["timing"]["arms"]}


def phase(arm, *names):
    total = 0
    for name in names:
        value = arm.get(name)
        if not value:
            continue
        total += sum(c["seconds"] for c in value) if isinstance(value, list) else value["seconds"]
    return total


def gated(report):
    """Why the hybrids did not run, when a gate stopped them (EX-13, SW-9, a failed build)."""
    found = {a["status_detail"].split(":")[0] or a["status"] for a in report["arms"]
             if a["arm"] in ("R01", "R10") and a["status"] != "ran"}
    return " / ".join(sorted(found))


def hybrid_part(report):
    a = arms(report)
    return (sum(a[h]["seconds"] - phase(a[h], "repeats") for h in ("R01", "R10") if h in a)
            + sum(phase(a[p], "swap", "rebuild", "selection_tests") for p in ("R00", "R11")))


def repeat_part(report):
    return sum(phase(a, "repeats") for a in arms(report).values())


def processes(report, *arm_names, kinds=("tests", "selection_tests", "repeats", "reruns")):
    """The test processes of the named arms, or of all."""
    total = 0
    for arm in report["timing"]["arms"]:
        if not arm_names or arm["arm"] in arm_names:
            for kind in kinds:
                total += sum(c["times"] for c in arm[kind]) if isinstance(arm[kind], list) else arm[kind]["times"]
    return total


def excesses(steps, timings, report, same_base):
    """revid's test seconds less the walk's, for the same tree and framework at both ends of the PR, and its cold
    build's less the walk's."""
    walk = {(int(t["k"]), t["step"]): t for t in timings if t["step"].startswith("test-")}
    last = max(int(s["k"]) for s in steps if s["tree"] in ("", "changed"))
    found = []
    for name, k in (("R00", 0), ("R11", last))[0 if same_base else 1:]:
        for run in arms(report)[name]["tests"]:
            own = walk.get((k, "test-" + run["channel"]))
            if own and own["exit"] not in ("124", "125") and run["times"] == 1:
                found.append(run["seconds"] - float(own["seconds"]))
    base = arms(report)["R00"]
    cold = {t["step"]: float(t["seconds"]) for t in timings if int(t["k"]) == 0}
    build = base["build"]["seconds"] - cold["build"] - (0 if base["resolution"]["times"] else cold.get("resolve", 0))
    return found, [build] if same_base and base["repair_rounds"] == 0 else []


def costs(steps, timings, states, windows, report, reports, per_process, per_cold_build, pins, same_base):
    """The sweep's parts for one cost-mode PR, its flags, its incremental builds, the repeats windows could share, its
    test processes and R11's resolution when it was charged."""
    seconds = collections.defaultdict(float)
    exits = {}
    for t in timings:
        seconds[int(t["k"]), t["step"]] += float(t["seconds"])
        exits[int(t["k"]), t["step"]] = int(t["exit"])
    part, flags, pr_arms = collections.OrderedDict(), [], arms(report)
    def step_sum(k, *prefixes):
        return sum(v for (at, name), v in seconds.items() if at == k and name.startswith(prefixes))
    resolution = phase(pr_arms["R00"], "resolution") if pr_arms["R00"]["resolution"]["times"] else seconds[0, "resolve"]
    walked = sorted(int(s["k"]) for s in states)
    part["anchor"] = resolution + step_sum(0, "checkout", "repair-", "test-") + seconds[0, "build"]
    part["builds"] = sum(step_sum(k, "checkout", "repair-") + seconds[k, "build"] for k in walked if k)
    charged = pins and any("manifest:" in s["paths"] for s in steps if int(s["k"]) > 0)
    charge = phase(pr_arms["R11"], "resolution") if charged else 0.0
    part["builds"] += charge
    part["tests"] = sum(step_sum(k, "test-") for k in walked if k)
    anchor_reruns = phase(pr_arms["R00"], "reruns") if same_base else 0.0
    part["hybrids"], part["repeats"], part["reruns"] = 0.0, 0.0, anchor_reruns
    count = sum(name.startswith("test-") for _, name in exits)
    count += processes(report, "R00", kinds=("reruns",)) if same_base else 0
    last_reruns, last_repeats, shared = {0: anchor_reruns}, {}, 0.0
    overheads = []
    base_of = {int(w["k"]): int(w["base"]) for w in windows}
    for w in windows:
        k, own = int(w["k"]), reports.get(int(w["k"]))
        if w["tier"] == "-":
            continue
        if own is None or own.get("error"):
            flags.append(f"window {k} unread")
            continue
        a = arms(own)
        part["repeats"] += repeat_part(own)
        count += (processes(own, "R01", "R10") + processes(own, "R00", kinds=("selection_tests", "repeats"))
                  + processes(own, "R11", kinds=("selection_tests", "repeats", "reruns")))
        shared += min(phase(a["R00"], "repeats"), last_repeats.get(base_of[k], 0))
        last_repeats[k] = phase(a["R11"], "repeats")
        if w["tier"] == "2":
            part["hybrids"] += hybrid_part(own)
            part["reruns"] += max(0, phase(a["R00"], "reruns") - last_reruns.get(base_of[k], 0))
            if gated(own):
                flags.append(f"commit {k} no hybrids: {gated(own)}")
        last_reruns[k] = phase(a["R11"], "reruns")
        part["reruns"] += last_reruns[k]
    whole = report["timing"]
    each = whole["classification_seconds"] + whole["findings_seconds"]
    for s in steps:
        if reviewable(s):
            own = reports.get(int(s["k"]))
            mine = own and not own.get("error") and own["timing"]
            overheads.append(mine["classification_seconds"] + mine["findings_seconds"] if mine else each)
    part["other"] = sum(overheads) + max(0, whole["total_seconds"] - each - sum(a["seconds"] for a in pr_arms.values()))
    part["process"] = per_process * sum(name.startswith("test-") for _, name in exits)
    builds = sum(name == "build" or name.startswith("repair-") for _, name in exits)
    part["supervision"] = per_cold_build + SUPERVISION * (builds - 1)
    for (k, name), code in sorted(exits.items()):
        if code in (124, 125) and name.startswith("test-") and k not in reports:
            flags.append(f"step {k} {name} stopped, its reruns not counted")
    for s in states:
        if s["state"] != "built":
            flags.append(f"step {s['k']} {s['state']}")
    cold = seconds[0, "build"]
    warm = [seconds[k, "build"] for k in walked if k and seconds[k, "build"] and exits.get((k, "build")) == 0]
    return part, flags, (warm, cold), shared, count, charge


def main(argv):
    history_path, sample_path, out, record_path, *rest = argv
    draw, corpus, marks_path = "tuning-1", "docs/corpus", None
    while rest:
        arg = rest.pop(0)
        if arg == "--corpus":
            corpus = rest.pop(0)
        elif arg == "--marks":
            marks_path = rest.pop(0)
        else:
            draw = arg
    build = {p["id"]: p for p in json.load(open(os.path.join(corpus, "draws", draw, "build.json"), encoding="utf-8"))["prs"]}
    history = collections.defaultdict(list)
    for step in rows(history_path):
        history[step["id"]].append(step)
    sample = {s["id"]: dict(s, n=n) for n, s in enumerate(rows(sample_path, ["id", "clone", "base", "head", "cutoff", "mode",
                                                                              "pins", "order", "commits"]), 1)}
    grouped = {}
    for name, columns in (("timings", ["id", "k", "step", "seconds", "exit", "before", "after"]), ("states", ["id", "k", "state"]),
                          ("windows", ["id", "k", "base", "tier", "moved"])):
        grouped[name] = collections.defaultdict(list)
        for line in rows(os.path.join(out, name + ".tsv"), columns):
            grouped[name][line["id"]].append(line)
    done = {line.strip() for line in open(os.path.join(out, "done.txt"), encoding="utf-8")}
    pairs, cold_builds, summaries = [], [], load_reports(out)
    anchored = {pr: history[pr][0]["sha"] == s["base"] for pr, s in sample.items()}
    for pr, s in sample.items():
        if s["mode"] == "cost" and pr in done:
            report = summaries[f"{s['n']}"]
            if report.get("timing"):
                tests, build_excess = excesses(history[pr], grouped["timings"][pr], report, anchored[pr])
                pairs += tests
                cold_builds += build_excess
    per_process = statistics.median(pairs) if pairs else 0.0
    per_cold_build = statistics.median(cold_builds) if cold_builds else 0.0
    costed, record, warm_all, as_walked = [], [], [], []
    for pr, steps in sorted(history.items()):
        own = sum(map(reviewable, steps))
        line = collections.OrderedDict(
            id=pr, landed=build[pr]["status"], own_commits=own,
            fixups=sum("fixup" in s["marks"] for s in steps), reverts=sum("revert" in s["marks"] for s in steps),
            base_advances=sum(s["kind"] == "base-advance" for s in steps), walked="-", buildable="", order="",
            anchor="", builds="", tests="", hybrids="", repeats="", reruns="", other="", process="", supervision="", sweep="", tier2="", ratio="",
            with_pr_view="", repeats_shared="", touching="", curated="", flags="")
        record.append(line)
        if pr not in sample:
            continue
        s, states = sample[pr], {int(x["k"]): x["state"] for x in grouped["states"][pr]}
        line["walked"] = s["mode"] if pr in done else "failed"
        if pr not in done:
            continue
        full = sum(reviewable(x) and states.get(int(x["k"])) == "built" for x in steps)
        production = sum(reviewable(x) and states.get(int(x["k"])) in ("built", "repaired", "production") for x in steps)
        line["buildable"] = f"{full}" if full == production else f"{full}+{production - full}"
        if s["mode"] != "cost":
            continue
        report = summaries[f"{s['n']}"]
        names = {int(w["k"]): f"{s['n']}-w{w['k']}" for w in grouped["windows"][pr]}
        reports = {k: summaries[name] for k, name in names.items() if name in summaries}
        if report.get("error") or not report.get("timing"):
            line["flags"] = "PR-level run unread"
            continue
        part, flags, (warm, cold), shared, count, charge = costs(steps, grouped["timings"][pr], grouped["states"][pr], grouped["windows"][pr],
                                          report, reports, per_process, per_cold_build,
                                          s["pins"] == "pins", anchored[pr])
        wall = next(float(t["seconds"]) for t in grouped["timings"][pr] if t["step"] == "revid")
        sweep = sum(part.values())
        both = sweep + hybrid_part(report) + repeat_part(report)
        both += report["timing"]["classification_seconds"] + report["timing"]["findings_seconds"]
        if not anchored[pr]:
            base = arms(report)["R00"]
            both += base["seconds"] - phase(base, "swap", "rebuild", "selection_tests", "repeats")
        both /= wall
        if gated(report) and any(v for k, v in (report.get("classes") or {}).items() if k != "unchanged"):
            flags.append(f"PR no hybrids: {gated(report)}")
        line.update({k: f"{v:.1f}" for k, v in part.items()})
        line.update(order=s["order"], sweep=f"{sweep:.1f}", tier2=f"{wall:.1f}", ratio=f"{sweep / wall:.2f}",
                    with_pr_view=f"{both:.2f}", repeats_shared=f"{(sweep - shared) / wall:.2f}",
                    touching=sum(w["tier"] == "2" for w in grouped["windows"][pr]), flags="; ".join(flags))
        warm_all += [w / cold for w in warm] if cold else []
        if production >= 2:
            as_walked.append((sweep - part["process"] - part["supervision"]) / wall)
            fair = (sweep - per_process * count) / (wall - per_process * processes(report))
            costed.append((pr, own, sweep / wall, both, part, sweep, wall, production, (sweep - shared) / wall, fair,
                           [str(s["n"])] + [names[k] for k in names if names[k] in summaries], charge))
    if marks_path:
        exposed = curate(record, history, marks_path)
    with open(record_path, "w", encoding="utf-8") as handle:
        handle.write("\t".join(record[0]) + "\n")
        for line in record:
            handle.write("\t".join(str(v) for v in line.values()) + "\n")

    print("# VA-8: the sweep against the PR-level tier 2 run (tuning-1)\n")
    print("Generated by `python3 -I Probes/CostStudy/sweep/summarize.py` (the columns are explained in its docstring).\n")
    print("```\n" + open(os.path.join(out, "meta.txt"), encoding="utf-8").read().strip() + "\n```\n")
    ratios = [c[2] for c in costed]
    first = {}
    for pr in sample:                       # the sample is in rank order: the first PR of each repository
        for c in costed:
            if c[0] == pr:
                first.setdefault(pr.split("#")[0], c[2])
    print("| Figure | Value |\n|---|---|")
    print(f"| Sweep ÷ PR-level tier 2, multi-commit PRs, curation not labelled | {spread(ratios)} |")
    print(f"| The same, one PR per repository | {spread(list(first.values()))} |")
    above = sum(r > 2 for r in ratios)
    print(f"| PRs above 2× | {above} of {len(ratios)} (so no choice of {2 * above + 1} or more of them has a median above 2×) |")
    print(f"| Sweep ÷ PR-level tier 2, repeats shared between adjacent windows | {spread([c[8] for c in costed])} |")
    print(f"| Sweep ÷ PR-level tier 2, as walked (revid's time around test processes and builds left out) | {spread(as_walked)} |")
    print(f"| Sweep ÷ PR-level tier 2, its time around test processes left out on both sides | {spread([c[9] for c in costed])} |")
    print(f"| revid's time around one test process | {spread(pairs, '{:.1f} s')} |")
    print(f"| revid's time around one cold build | {spread(cold_builds, '{:.1f} s')} |")
    print(f"| With the PR view ÷ PR-level tier 2 | {spread([c[3] for c in costed])} |")
    for low, high in ((2, 2), (3, 3), (4, 6), (7, 15)):
        group = [c[2] for c in costed if low <= c[7] <= high]
        print(f"| Sweep ÷ tier 2, {low if low == high else f'{low}–{high}'} buildable commits | {spread(group)} |")
    for label, key, test in (("with hybrids", "hybrids", True), ("without hybrids", "hybrids", False),
                             ("with repeats", "repeats", True), ("without repeats", "repeats", False)):
        print(f"| Sweep ÷ tier 2, {label} in the sweep | {spread([c[2] for c in costed if (c[4][key] > 0) == test])} |")
    for label, key in (("hybrids", "hybrids"), ("repeats", "repeats"), ("revid's time around the walk's test processes", "process"), ("the anchor", "anchor")):
        print(f"| Share of the sweep: {label} | {spread([c[4][key] / c[5] for c in costed], '{:.0%}')} |")
    per = [(c[4]["builds"] - c[11] + c[4]["tests"]) / (len(grouped["states"][c[0]]) - 1) for c in costed]
    print(f"| One more commit's build and tests, as walked | {spread(per, '{:.1f} s')} |")
    def around(c):
        analysis = [x["classification_seconds"] + x["findings_seconds"] for x in (summaries[n]["timing"] for n in c[10])]
        return statistics.mean(analysis)
    steps_of = lambda c: len(grouped["states"][c[0]]) - 1
    later = lambda c: sum(int(t["k"]) > 0 and t["step"].startswith("test-") for t in grouped["timings"][c[0]])
    whole = [p + per_process * later(c) / steps_of(c) + SUPERVISION + around(c) for p, c in zip(per, costed)]
    print(f"| One more commit in the sweep, before hybrids and repeats (with revid's time around its build and tests, and its "
          f"analysis) | {spread(whole, '{:.1f} s')} |")
    print(f"| Incremental build ÷ the anchor's cold build, per commit | {spread(warm_all)} |")
    print(f"| Sweep | {spread([c[5] for c in costed], '{:.0f} s')} |")
    print(f"| PR-level tier 2 | {spread([c[6] for c in costed], '{:.0f} s')} |")
    pooled = collections.Counter()
    for c in costed:
        pooled.update(c[4])
    total = sum(pooled.values())
    pure = [sum(c[4][k] for k in ("anchor", "builds", "tests", "process", "supervision")) / c[5] for c in costed]
    moved = [(c[4]["hybrids"] + c[4]["repeats"] + c[4]["reruns"]) / c[5] for c in costed]
    print(f"| Share of the sweep: pure arms (anchor, builds, tests, revid's time around both) | {spread(pure, '{:.0%}')} |")
    print(f"| Share of the sweep: hybrids, repeats and reruns | {spread(moved, '{:.0%}')} |")
    print(f"| All sweeps ÷ all PR-level runs | {total:.0f} s ÷ {sum(c[6] for c in costed):.0f} s = "
          f"{total / sum(c[6] for c in costed):.2f}× |")
    print(f"| All sweeps, by part | {', '.join(f'{k} {v / total:.1%}' for k, v in pooled.items())} |")
    walked = [r for r in record if r["walked"] in ("cost", "build")]
    two = sum(sum(map(int, str(r["buildable"]).split("+"))) >= 2 for r in walked)
    strict = sum(int(str(r["buildable"]).split("+")[0]) >= 2 for r in walked)
    print(f"\nPRs with at least 2 buildable commits: {two} of {len(record)} drawn ({strict} counting only commits whose tests "
          f"build too); {len(walked)} walked, {sum(r['walked'] == 'failed' for r in record)} failed or unfinished. Not walked with 2 or more commits of "
          f"their own: {sum(r['walked'] == '-' and r['own_commits'] >= 2 for r in record)}.\n")
    if marks_path:
        loose = [r for r in walked if sum(map(int, str(r["buildable"]).split("+"))) >= 2]
        strict_rows = [r for r in walked if int(str(r["buildable"]).split("+")[0]) >= 2]
        shown = [("at least 2 buildable commits", loose), ("at least 2 commits whose tests build", strict_rows)]
        if exposed:
            shown.append((f"at least 2 buildable commits, without the {len(exposed)} pilot-exposed",
                          [r for r in loose if r["id"] not in exposed]))
        for name, denominator in shown:
            yes = sum(r["curated"] == "yes" for r in denominator)
            judged = sum(r["curated"] in ("yes", "no") for r in denominator)
            share = f" ({yes / judged:.0%} of those judged)" if judged else ""
            print(f"Curated by the labellers' marks (at most {TANGLED_K} tangled or unclear), PRs with {name}: {yes} of "
                  f"{judged} judged{share}; {len(denominator) - judged} not fully marked; {len(denominator)} in all.\n")
    head = ["PR", "commits", "buildable", "touching", "anchor", "builds", "tests", "hybrids", "repeats", "reruns", "other", "process", "supervision", "sweep (s)",
            "tier 2 (s)", "ratio", "with PR view", "repeats shared", "notes"]
    print("| " + " | ".join(head) + " |\n|" + "---|" * len(head))
    for r in sorted((r for r in record if r["ratio"]), key=lambda r: float(r["ratio"])):
        print("| " + " | ".join(str(r[k]) for k in ("id", "own_commits", "buildable", "touching", "anchor", "builds", "tests",
              "hybrids", "repeats", "reruns", "other", "process", "supervision", "sweep", "tier2", "ratio", "with_pr_view", "repeats_shared", "flags")) + " |")


if __name__ == "__main__":
    main(sys.argv[1:])
