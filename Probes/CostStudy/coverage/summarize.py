"""Summarise the coverage cost study (issue #16) into Markdown tables.

usage: python3 -I summarize.py REPORTS_DIR [--tier2 DIR] TIMINGS.tsv [TIMINGS.tsv ...] > coverage-tables.md
       python3 -I summarize.py --corpus OUT_DIR SAMPLE.tsv > coverage-corpus.md

The second form reads guest.sh's results (the corpus PRs, run in the VM): OUT_DIR/round1 and round2's timings and
work files, and OUT_DIR/reports/<label>-r<round>.json, guest.sh's summary of each round's revid report. There, (d)
takes each PR's Tier 2 and head build+test as the mean of its two rounds.

Reads lib.sh's timing lines (label, step, seconds, exit, load before, load after) and the revid PR
reports for the held and flagged counts and E94's timing block. Medians are statistics.median; p90 is
the nearest-rank p90 (the ceil(0.9 n)-th smallest), as in docs/m0-real-repo-run.md.
"""
import collections
import json
import math
import os
import statistics
import sys

REPORTS = {  # PR label -> report with the held count and flagged rows (latest run of that PR)
    "swift-log-522": "results-v3/swift-log-522.json",
    "swift-http-types-155": "results/swift-http-types-155.json",
    "swift-system-367": "results-v3/swift-system-367.json",
    "swift-numerics-352": "results/swift-numerics-352-v2.json",
    "swift-custom-dump-170": "results/swift-custom-dump-170-v2.json",
    "swift-service-lifecycle-250": "results/swift-service-lifecycle-250.json",
    "swift-argument-parser-961": "results/swift-argument-parser-961-v2.json",
    "swift-async-algorithms-451": "results-v3/swift-async-algorithms-451.json",
    "swift-case-paths-248": "results/swift-case-paths-248-v2.json",
}
ORDER = list(REPORTS)
WORK = {}  # "<pr>-r<round>" -> that round's work directory


def p90(values):
    ordered = sorted(values)
    return ordered[max(0, math.ceil(0.9 * len(ordered)) - 1)]


def stats(values):
    values = [v for v in values if v is not None]
    if not values:
        return "–"
    if len(values) == 1:
        return f"{values[0]:.2f} (n=1)"
    return f"{statistics.median(values):.2f} / {p90(values):.2f} (n={len(values)})"


def read_timings(paths):
    """label -> step -> [seconds...] (repeated steps such as held runs keep every value), plus
    failures and loads."""
    table = collections.defaultdict(lambda: collections.defaultdict(list))
    failures, loads = [], []
    for path in paths:
        directory = os.path.dirname(os.path.abspath(path))
        with open(path) as handle:
            for line in handle:
                label, step, seconds, code, before, after = line.rstrip("\n").split("\t")
                table[label][step].append(float(seconds))
                WORK[label.split("/")[0]] = os.path.join(directory, "work")
                loads += [float(before), float(after)]
                if code != "0":
                    failures.append(f"{label} {step} exit {code}")
    return table, failures, loads


def one(steps, name):
    values = steps.get(name)
    return values[0] if values else 0.0


def pr_and_round(label):
    head, _, rest = label.partition("/")
    pr, _, rnd = head.rpartition("-r")
    return pr, rnd, rest


def flagged(document):
    if "flagged" in document:  # guest.sh's summary
        return tuple(document["flagged"])
    rows = [r for r in document["rows"]
            if r["verdict"]["level"] != "neutral" or r["class"] == "new" or r["class"].startswith("modified")]
    idle = ("NOT-RUN", "\u2014", None)
    not_run = [r for r in rows
               if all((r["cells"].get(a) or {}).get("label") in idle for a in ("R00", "R11"))]
    return len(rows), len(not_run)


def main():
    args = sys.argv[1:]
    corpus = args[0] == "--corpus"
    docs, sources, rounds = {}, {}, {}
    if corpus:
        out_dir, sample = args[1], args[2]
        with open(sample) as handle:
            labels = [line.split("\t")[5] for line in handle.read().splitlines()[1:] if line]
        ORDER[:] = labels
        paths = [os.path.join(out_dir, f"round{r}", "timings.tsv") for r in (1, 2)]
        paths = [p for p in paths if os.path.exists(p)]
        for pr in labels:
            found = []
            for r in (1, 2):
                path = os.path.join(out_dir, "reports", f"{pr}-r{r}.json")
                if os.path.exists(path):
                    with open(path) as handle:
                        summary = json.load(handle)
                    if "error" not in summary and summary.get("timing"):
                        found.append(summary)
            if found:
                docs[pr], rounds[pr] = found[0], found
                sources[pr] = f"{len(found)} round{'s' if len(found) > 1 else ''}"
    else:
        reports_dir = args.pop(0)
        fresh_dir = None
        if args and args[0] == "--tier2":
            args.pop(0)
            fresh_dir = args.pop(0)
        paths = args
        for pr, rel in REPORTS.items():
            path = os.path.join(reports_dir, rel)
            fresh = os.path.join(fresh_dir, pr + ".json") if fresh_dir else None
            if fresh and os.path.exists(fresh) and os.path.getsize(fresh) > 0:
                path = fresh
            sources[pr] = "fresh (tier2.sh)" if path == fresh else rel
            with open(path) as handle:
                docs[pr] = json.load(handle)
            rounds[pr] = [docs[pr]]
    table, failures, loads = read_timings(paths)

    out = []
    w = out.append
    # (a) pure arms
    w("### (a) Pure arm, cold build + test, plain against instrumented (head tree)\n")
    w("Seconds. Tests = revid's channel runs (Swift Testing, then `--parallel` XCTest, as the package has them). "
      "Cov tests run the instrumented bundles with `LLVM_PROFILE_FILE` (SW-22); merge = `llvm-profdata merge "
      "-sparse`, export = `llvm-cov export` JSON of every production file. SwiftPM cov = the same channel runs with "
      "`swift test --enable-code-coverage` (its own merge and JSON export inside). Ratios are instrumented ÷ plain.\n")
    w("| PR | Round | Plain build | Plain tests | Plain B+T | Cov build | Cov tests | Merge | Export | Cov B+T+M+E "
      "| Build × | Tests × | Total × | SwiftPM cov tests | Profiles | Export MB |")
    w("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    per_pr = collections.defaultdict(lambda: collections.defaultdict(list))
    for label in sorted(table):
        pr, rnd, rest = pr_and_round(label)
        if rest != "plain":
            continue
        plain = table[label]
        cov = table.get(label.replace("/plain", "/cov"))
        if not cov:
            continue
        pb, pt = one(plain, "build"), one(plain, "test-st") + one(plain, "test-xc")
        cb, ct = one(cov, "build"), one(cov, "test-st") + one(cov, "test-xc")
        m, e = one(cov, "merge"), one(cov, "export")
        st = one(cov, "spm-test-st") + one(cov, "spm-test-xc")
        work = os.path.join(WORK[f"{pr}-r{rnd}"], f"{pr}-r{rnd}-cov", "logs")
        profiles = read_text(os.path.join(work, "profraw-count.txt"))
        size = read_text(os.path.join(work, "export-bytes.txt"))
        size = f"{int(size) / 1e6:.1f}" if size else "–"
        row = dict(pb=pb, pt=pt, pbt=pb + pt, cb=cb, ct=ct, me=m + e, cbt=cb + ct + m + e, bx=cb / pb,
                   tx=ct / pt if pt else None, totx=(cb + ct + m + e) / (pb + pt), spm=st,
                   spmx=(cb + st) / (pb + pt))
        for k, v in row.items():
            per_pr[pr][k].append(v)
        w(f"| {pr} | {rnd} | {pb:.1f} | {pt:.1f} | {pb + pt:.1f} | {cb:.1f} | {ct:.1f} | {m:.2f} | {e:.2f} | "
          f"{cb + ct + m + e:.1f} | {cb / pb:.2f} | {fmt(row['tx'])} | {row['totx']:.2f} | {st:.1f} | {profiles or '–'} "
          f"| {size} |")
    w("")
    all_obs = lambda k: [v for pr in per_pr for v in per_pr[pr][k] if v is not None]
    pr_means = lambda k: [statistics.mean([v for v in per_pr[pr][k] if v is not None])
                          for pr in per_pr if any(v is not None for v in per_pr[pr][k])]
    w("| Figure | Median / p90 over every observation | Median / p90 over PRs (mean of rounds) |")
    w("|---|---|---|")
    for key, name in [("bx", "Build ×"), ("tx", "Tests ×"), ("totx", "Total × (B+T+merge+export)"),
                      ("spmx", "Total × with SwiftPM's coverage path"), ("me", "Merge + export (s)"),
                      ("pbt", "Plain head B+T (s)"), ("cbt", "Instrumented B+T+M+E (s)")]:
        w(f"| {name} | {stats(all_obs(key))} | {stats(pr_means(key))} |")
    w("")

    # (b) hybrids
    w("### (b) Hybrid R01 (base production + head tests), plain against instrumented\n")
    w("Seconds. Pure build = the production revision's first build in a fresh workspace (cold); hybrid build = "
      "the incremental build after the overlay swap, test bundles deleted first (as revid); hybrid tests = the "
      "R01 selection from the PR report, revid's filters.\n")
    w("| PR | Round | Selection (ST/XC) | Plain pure build | Plain hybrid build | Plain hybrid tests | Cov pure build "
      "| Cov hybrid build | Cov hybrid tests | Merge+export | Hybrid build × | Hybrid B+T × (incl. M+E) | Pure build × |")
    w("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    hyb = collections.defaultdict(list)
    for label in sorted(table):
        pr, rnd, rest = pr_and_round(label)
        if rest != "R01/plain":
            continue
        plain, cov = table[label], table.get(label.replace("/plain", "/cov"))
        if not cov:
            continue
        sel = read_text(os.path.join(WORK[f"{pr}-r{rnd}"], f"{pr}-r{rnd}-R01-plain", "logs",
                                     "selection-counts.txt")) or "–"
        php, phb = one(plain, "pure-build"), one(plain, "hybrid-build")
        pht = one(plain, "hybrid-test-st") + one(plain, "hybrid-test-xc")
        chp, chb = one(cov, "pure-build"), one(cov, "hybrid-build")
        cht = one(cov, "hybrid-test-st") + one(cov, "hybrid-test-xc")
        me = one(cov, "merge") + one(cov, "export")
        hb, hbt, pbx = chb / phb, (chb + cht + me) / (phb + pht), chp / php
        hyb["hb"].append(hb)
        hyb["hbt"].append(hbt)
        hyb["pbx"].append(pbx)
        hyb["extra"].append(chb + cht + me - phb - pht)
        hyb["share"].append(phb / php)
        w(f"| {pr} | {rnd} | {sel.replace(' ', '/')} | {php:.1f} | {phb:.1f} | {pht:.1f} | {chp:.1f} | {chb:.1f} | "
          f"{cht:.1f} | {me:.2f} | {hb:.2f} | {hbt:.2f} | {pbx:.2f} |")
    w("")
    w("| Figure | Median / p90 |")
    w("|---|---|")
    for key, name in [("hb", "Hybrid build ×"), ("hbt", "Hybrid build + selection tests × (incl. merge+export)"),
                      ("pbx", "Pure (production) cold build ×"), ("extra", "Seconds added per instrumented hybrid"),
                      ("share", "Plain hybrid build ÷ plain pure build")]:
        w(f"| {name} | {stats(hyb[key])} |")
    w("")
    if not corpus:
        w(f"Seconds added per instrumented hybrid range from {min(hyb['extra']):.2f} to {max(hyb['extra']):.2f}: "
          "within run-to-run noise (several are negative). The SM-8 model in (d) counts a negative delta as 0.\n")
    elif hyb["extra"]:
        w(f"Seconds added per instrumented hybrid range from {min(hyb['extra']):.2f} to {max(hyb['extra']):.2f}. "
          "The SM-8 model in (d) counts a negative delta as 0.\n")
    else:
        w("No hybrid ran a selection.\n")

    # (c) held coverage
    w("### (c) SW-23 held-coverage mode: one instrumented run per held test (build reused)\n")
    text = ("Seconds per held test. Run = revid's single-test `swift test --skip-build --filter` (XCTest with "
            "`--parallel`) on the instrumented build with `LLVM_PROFILE_FILE`; M+E = merge + lcov export of the PR's "
            "changed production files; SwiftPM = the same run with `--enable-code-coverage`; direct = the bundle run "
            "without `swift test` (`xcrun xctest -XCTest` for XCTest, from round 1; `swiftpm-testing-helper` for Swift "
            "Testing, round 2 only). Extrapolation = held count × median per-test (run+M+E), one side.\n")
    if corpus:
        text = text.replace("from round 1; ", "").replace(", round 2 only", "")
    w(text)
    w("| PR | Tests (ST/XC) | Run | M+E | Run+M+E | SwiftPM path | Direct bundle run | Held (report) | "
      "Held mode, one side (s) | ÷ probe's plain B+T (no resolution) | ÷ E94 head B+T |")
    w("|---|---|---|---|---|---|---|---|---|---|---|")
    held_all = collections.defaultdict(list)
    for pr in ORDER:
        runs, mes, totals, spm, direct = [], [], [], [], []
        kinds = collections.Counter()
        for label in table:
            p, rnd, rest = pr_and_round(label)
            if p != pr or not rest.startswith("held/"):
                continue
            steps = table[label]
            kinds[rest.split("/")[1]] += len(steps["held-test"])
            runs += steps["held-test"]
            me = [a + b for a, b in zip(steps["held-merge"], steps["held-export"])]
            mes += me
            totals += [a + b for a, b in zip(steps["held-test"], me)]
            spm += steps["held-spm"]
            direct += steps.get("held-direct", [])
        if not runs or pr not in docs:
            continue
        held = statistics.mean(held_count(d) for d in rounds[pr])
        per = statistics.median(totals)
        plain_bt = statistics.mean(per_pr[pr]["pbt"]) if per_pr[pr]["pbt"] else None
        extra = held * per
        for k, v in (("run", runs), ("me", mes), ("tot", totals), ("spm", spm), ("direct", direct)):
            held_all[k] += v
        held_all["ratio"].append(extra / plain_bt if plain_bt else None)
        heads = [(d.get("timing") or {}).get("head_build_test_seconds") for d in rounds[pr]]
        heads = [h for h in heads if h]
        e94 = statistics.mean(heads) if heads else None
        held_all["ratio94"].append(extra / e94 if e94 else None)
        w(f"| {pr} | {kinds['st']}/{kinds['xc']} | {stats(runs)} | {stats(mes)} | {stats(totals)} | {stats(spm)} | "
          f"{stats(direct)} | {count(held)} | {extra:.0f} | {fmt(extra / plain_bt if plain_bt else None)} | "
          f"{fmt(extra / e94 if e94 else None)} |")
    w("")
    if not corpus:
        w("The six tests per package are the same in both rounds, so n counts runs: 108 runs of 54 distinct tests "
          "(91 direct runs).\n")
    else:
        differ = []
        for pr in ORDER:
            picks = []
            for r in (1, 2):
                path = os.path.join(out_dir, f"round{r}", "work", f"{pr}-r{r}-cov", "held", "picked.txt")
                if os.path.exists(path):
                    with open(path) as handle:
                        picks.append(handle.read())
            if len(picks) == 2 and picks[0] != picks[1]:
                differ.append(pr)
        same = ("Both rounds picked the same tests" if not differ else
                "Both rounds picked the same tests except in " + ", ".join(differ) + " (picked anew in each round)")
        w(f"{same}; n counts runs: {len(held_all['run'])} runs ({len(held_all['direct'])} direct runs).\n")
    w("| Figure (every sampled run) | Median / p90 |")
    w("|---|---|")
    for key, name in [("run", "Instrumented single-test run (s)"), ("me", "Merge + changed-file export (s)"),
                      ("tot", "Per held test, run + M+E (s)"), ("spm", "Per held test, SwiftPM path (s)"),
                      ("direct", "Per held test, direct bundle run (s)"),
                      ("ratio", "Held mode (one side) ÷ the probe's plain B+T, over PRs"),
                      ("ratio94", "Held mode (one side) ÷ E94's head B+T, over PRs")]:
        w(f"| {name} | {stats(held_all[key])} |")
    w("")

    # SW-23 default per-test coverage (flagged ∪ new/modified) and SM-8
    w("### (d) SM-8: Tier 2 ÷ head build+test, without and with coverage\n")
    w(("Tier 2 and head B+T from E94's timing block, the mean of guest.sh's two Tier 2 runs. " if corpus else
       "Tier 2 and head B+T from E94's timing block (the v3 report, or a fresh tier2.sh run where the saved report predates E94). ")
      + "Coverage terms from (a)–(c) for the same PR, "
      "measured on the head tree and applied to both pure sides. In place: the pure arms themselves are built "
      "and run instrumented (adds the build and test deltas plus merge+export, per side). Separate (SW-22's "
      "wording): an extra cold instrumented build + instrumented test runs + merge+export per side. Per-test: "
      "flagged ∪ new/modified rows (SW-23's default) that ran in a pure arm (rows NOT-RUN in both pure arms "
      "left out) × the PR's median per-test cost, on both sides (upper "
      "bound; an N row reads R11 only). Hybrids: + the instrumented hybrid's extra seconds (b) per hybrid that "
      "ran, PR's own figure where measured, else the (b) median. Held: + held count × the PR's median per-test cost (run + merge + export) on R11 alone (added and changed "
      "lines), on both sides (deleted lines read base-side coverage, WL-5), and on R11 with the direct bundle run's "
      "median in place of `swift test` (plus the same merge + export).\n")
    w("| PR | Report | Tier 2 (s) | Head B+T (s) | Plain × | Per-test rows (not-run) | Per-test term ÷ head B+T | "
      "+ in place × | + separate × | "
      "+ instrumented hybrids × (hybrids run) | Held | + held mode, R11 × | + held mode, both sides × | "
      "+ held mode, R11, direct runs × |")
    w("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    hyb_by_pr = collections.defaultdict(list)
    for label in table:
        pr, rnd, rest = pr_and_round(label)
        if rest == "R01/cov":
            plain = table[label.replace("/cov", "/plain")]
            cov = table[label]
            hyb_by_pr[pr].append(one(cov, "hybrid-build") + one(cov, "hybrid-test-st") + one(cov, "hybrid-test-xc")
                                 + one(cov, "merge") + one(cov, "export") - one(plain, "hybrid-build")
                                 - one(plain, "hybrid-test-st") - one(plain, "hybrid-test-xc"))
    hyb_median = statistics.median(hyb["extra"]) if hyb["extra"] else 0.0
    sm8 = collections.defaultdict(list)
    sm8_no_timeout = collections.defaultdict(list)  # PRs with no TIMEOUT cell (watchdog time dominates the rest)
    for pr in ORDER:
        timing = docs[pr].get("timing") if pr in docs else None
        if not timing or not per_pr[pr]["pbt"]:
            continue
        tier2 = statistics.mean([d["timing"]["total_seconds"] for d in rounds[pr]])
        head = statistics.mean([d["timing"]["head_build_test_seconds"] for d in rounds[pr]])
        mean = lambda k: statistics.mean(per_pr[pr][k])
        inplace = 2 * (mean("cb") - mean("pb") + mean("ct") - mean("pt") + mean("me"))
        separate = 2 * (mean("cb") + mean("ct") + mean("me"))
        per_test_cost = statistics.median(held_tot(table, pr)) if held_tot(table, pr) else 0.0
        # Counts that a run decides (flagged rows, held tests, hybrids run) are each PR's mean over its rounds too.
        counts = [flagged(d) for d in rounds[pr]]
        rows = statistics.mean(c[0] for c in counts)
        not_run = statistics.mean(c[1] for c in counts)
        per_test = 2 * (rows - not_run) * per_test_cost
        hybrids = statistics.mean(sum(1 for a in d["timing"]["arms"] if a["arm"] in ("R01", "R10") and a["seconds"] > 0)
                                  for d in rounds[pr])
        hextra = hybrids * max(0.0, statistics.mean(hyb_by_pr[pr]) if hyb_by_pr.get(pr) else hyb_median)
        held_n = statistics.mean(held_count(d) for d in rounds[pr])
        base = tier2 + inplace + per_test + hextra
        direct = held_direct(table, pr)
        direct_cost = (statistics.median(direct) + statistics.median(held_me(table, pr))) if direct else None
        sm8["pertest"].append(per_test / head)
        sm8["inplace_delta"].append(inplace / head)
        sm8["separate_delta"].append(separate / head)
        sm8["inplace_pt_delta"].append((inplace + per_test) / head)
        values = dict(plain=tier2 / head, inplace_np=(tier2 + inplace) / head, separate_np=(tier2 + separate) / head,
                      inplace=(tier2 + inplace + per_test) / head,
                      separate=(tier2 + separate + per_test) / head,
                      hybrid=base / head,
                      held1=(base + held_n * per_test_cost) / head,
                      held2=(base + 2 * held_n * per_test_cost) / head,
                      helddirect=(base + held_n * direct_cost) / head if direct_cost else None)
        if corpus:
            timeouts = any(d["timeouts"] for d in rounds[pr])
        else:
            timeouts = any((c or {}).get("label") == "TIMEOUT" for r in docs[pr]["rows"] for c in r["cells"].values())
        for k, v in values.items():
            if v is not None:
                sm8[k].append(v)
                if not timeouts:
                    sm8_no_timeout[k].append(v)
        w(f"| {pr} | {sources[pr]} | {tier2:.1f} | {head:.1f} | {values['plain']:.2f} | {count(rows)} ({count(not_run)}) | "
          f"{per_test / head:.2f} | {values['inplace']:.2f} | "
          f"{values['separate']:.2f} | {values['hybrid']:.2f} ({count(hybrids)}) | {count(held_n)} | {values['held1']:.2f} | "
          f"{values['held2']:.2f} | {fmt(values['helddirect'])} |")
    w("")
    w("| Multiplier | Median / p90, every PR | Median / p90, PRs with no TIMEOUT cell |")
    w("|---|---|---|")
    for key, name in [("plain", "Tier 2, no coverage"), ("inplace_np", "+ pure-arm coverage, in place"),
                      ("separate_np", "+ pure-arm coverage, separate build"),
                      ("inplace", "+ pure-arm coverage, in place, + per-test"),
                      ("separate", "+ pure-arm coverage, separate build, + per-test"),
                      ("hybrid", "+ instrumented hybrids"), ("held1", "+ held-coverage mode, R11 only"),
                      ("held2", "+ held-coverage mode, both pure sides"),
                      ("helddirect", "+ held-coverage mode, R11 only, direct bundle runs")]:
        w(f"| {name} | {stats(sm8[key])} | {stats(sm8_no_timeout[key])} |")
    w("")
    if not corpus:
        w("With n ≤ 9 the nearest-rank p90 is the maximum: over every PR it is one PR's single Tier 2 run "
          "(service-lifecycle 250 for the plain multiplier). The per-test term alone (both sides, an upper bound) "
          f"ranges from {min(sm8['pertest']):.2f} to {max(sm8['pertest']):.2f}× head B+T.\n")
    elif sm8["pertest"]:
        w(f"PRs in (d): {len(sm8['plain'])}. Tier 2, head B+T, per-test rows, held tests and hybrids run are each PR's mean over its rounds. The per-test "
          f"term alone (both sides, an upper bound) ranges from {min(sm8['pertest']):.2f} to "
          f"{max(sm8['pertest']):.2f}× head B+T.\n")
        for key, name in (("inplace_delta", "in place"), ("inplace_pt_delta", "in place with per-test runs"),
                          ("separate_delta", "separate build")):
            w(f"Pure-arm coverage, {name}, adds a median {statistics.median(sm8[key]):.2f}× head B+T "
              f"({min(sm8[key]):.2f} to {max(sm8[key]):.2f}).\n")
    w(f"Load average (1 min) across every timed step: median {statistics.median(loads):.2f}, "
      f"max {max(loads):.2f}, min {min(loads):.2f}.\n")
    if failures:
        w("Non-zero exits: " + "; ".join(sorted(set(failures))) + "\n")
    print("\n".join(out))


def count(value):
    """A count, or a mean of counts over rounds: whole numbers print as integers."""
    return f"{value:g}" if value != int(value) else str(int(value))


def held_count(document):
    return document["held"] if "held" in document else document["headline"]["held"]


def held_steps(table, pr, step):
    values = []
    for label in table:
        p, _, rest = pr_and_round(label)
        if p == pr and rest.startswith("held/"):
            values += table[label].get(step, [])
    return values


def held_direct(table, pr):
    return held_steps(table, pr, "held-direct")


def held_me(table, pr):
    return [a + b for a, b in zip(held_steps(table, pr, "held-merge"), held_steps(table, pr, "held-export"))]


def held_tot(table, pr):
    totals = []
    for label in table:
        p, _, rest = pr_and_round(label)
        if p == pr and rest.startswith("held/"):
            s = table[label]
            totals += [a + b + c for a, b, c in zip(s["held-test"], s["held-merge"], s["held-export"])]
    return totals


def fmt(value):
    return "–" if value is None else f"{value:.2f}"


def read_text(path):
    try:
        with open(path) as handle:
            return handle.read().strip()
    except OSError:
        return None


main()
