#!/usr/bin/env python3
"""Tables for ../results/mutation.md from run.sh's output (M0, issue #17).

usage: summarize.py REPOS_DIR TIER2_DIR[,TIER2_DIR...] RUNS_DIR [RUNS_DIR ...]

REPOS_DIR    the real-repository clones (read only: `git diff` for the PR's production diff size)
TIER2_DIR    folders of fresh `revid pr --format json` reports with E94's timing block, named
             <package>-<PR>.json; the first one that has a PR wins
RUNS_DIR     run.sh's output folders (one per round); a PR in several is one observation each

Prints Markdown: per run, the selection, outcomes, phases and ratios; then medians and
nearest-rank p90 over the runs that tested mutants.
"""
import json
import math
import os
import re
import subprocess
import sys


def nearest_rank(values, q):
    v = sorted(values)
    if not v:
        return None
    return v[max(0, math.ceil(q * len(v)) - 1)]


def median(values):
    v = sorted(values)
    if not v:
        return None
    n = len(v)
    return v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) / 2


def fmt(x, digits=1):
    if x is None:
        return "–"
    if isinstance(x, int):
        return str(x)
    return f"{x:.{digits}f}"


def read_meta(path):
    meta = {}
    with open(path) as f:
        for tok in f.read().split():
            k, _, v = tok.partition("=")
            meta[k] = v
    return meta


def diff_size(repos, pkg, base, head):
    """Production Swift diff (Sources/), as in the PR selection: files, +lines, -lines, hunks."""
    repo = os.path.join(repos, pkg)
    spec = ["--", "Sources/**.swift", "Sources/*.swift"]
    num = subprocess.run(["git", "-C", repo, "diff", "--numstat", base, head] + spec,
                         capture_output=True, text=True).stdout.split("\n")
    files = add = dele = 0
    for line in num:
        parts = line.split("\t")
        if len(parts) == 3:
            files += 1
            add += int(parts[0]) if parts[0].isdigit() else 0
            dele += int(parts[1]) if parts[1].isdigit() else 0
    u0 = subprocess.run(["git", "-C", repo, "diff", "-U0", base, head] + spec,
                        capture_output=True, text=True).stdout
    hunks = sum(1 for line in u0.split("\n") if line.startswith("@@"))
    return files, add, dele, hunks


MARKERS = [
    ("copy", "Copying your project"),
    ("coverage", "Running tests with coverage enabled"),
    ("discovery", "Discovering Swift files"),
    ("baseline", "Running your test suite to determine a baseline"),
    ("mutants", "Determined baseline"),
    ("report", "SwiftMutator finished running"),
]


def phases(run_log, start, wall):
    """Seconds per phase from run.log's epoch prefixes: setup (start-up and git), copy, coverage
    run, discovery, baseline (build with every switch, test, timed run, worker set-up), mutants,
    report (and exit). A phase whose marker is missing is folded into the one before."""
    stamps = {}
    lines = []
    with open(run_log, errors="replace") as f:
        for line in f:
            t, _, text = line.partition(" ")
            try:
                lines.append((float(t), text))
            except ValueError:
                continue
    for name, marker in MARKERS:
        for t, text in lines:
            if marker in text:
                stamps[name] = t
                break
    order = ["setup"] + [n for n, _ in MARKERS]
    times = {"setup": start}
    times.update(stamps)
    times["end"] = start + wall
    present = [n for n in order if n in times] + ["end"]
    out = {n: None for n in order}
    for a, b in zip(present, present[1:]):
        out[a] = max(0.0, times[b] - times[a])  # meta's wall is rounded to 0.1 s
    return out, lines


def outcomes(results_path):
    """Last line per mutant key (a rerun replaces the first run)."""
    header, end = None, None
    last = {}
    reruns = 0
    with open(results_path) as f:
        for line in f:
            r = json.loads(line)
            kind = r.get("kind")
            if kind == "header" and header is None:
                header = r
            elif kind == "end":
                end = r
            elif kind == "mutant":
                key = (r["path"], r["mutationOperatorId"], r["line"], r["column"], r.get("occurrence", 0))
                if "rerun" in r:
                    reruns += 1
                last[key] = r
    c = {"killed": 0, "survived": 0, "not_covered_run": 0, "timeout": 0, "build_error": 0,
         "kill_complete": 0, "kill_stopped_first": 0, "mutant_seconds": 0.0}
    for r in last.values():
        o = r["outcome"]
        c["mutant_seconds"] += r.get("durationSeconds", 0.0)
        if o in ("failed", "runtimeError"):
            c["killed"] += 1
            if r.get("endedBy") == "exited" and r.get("failedTestCount") == len(r.get("killedBy", [])):
                c["kill_complete"] += 1
            if r.get("endedBy") in ("stoppedAtFailedTest", "stoppedAtCrash"):
                c["kill_stopped_first"] += 1
        elif o == "passed":
            if r.get("activated") is False:
                c["not_covered_run"] += 1
            else:
                c["survived"] += 1
        elif o == "timeout":
            c["timeout"] += 1
        elif o == "buildError":
            c["build_error"] += 1
    c["tested"] = len(last)
    c["reruns"] = reruns
    return header, end, c


def tier2(dirs, pkg, pr):
    for d in dirs:
        p = os.path.join(d, f"{pkg}-{pr}.json")
        if os.path.exists(p):
            t = json.load(open(p)).get("timing") or {}
            if "total_seconds" in t:
                return t["total_seconds"], t.get("head_build_test_seconds"), p
    return None, None, None


def main():
    repos, tier2_dirs, runs = sys.argv[1], sys.argv[2].split(","), sys.argv[3:]
    rows = []
    for rd in runs:
        base = os.path.basename(os.path.normpath(rd))
        variant = "config" if "cfg" in base else "full kill list" if "full" in base else "default"
        rnd = (re.sub(r"\D", "", base) or "1") + ("" if variant == "default" else f" ({variant})")
        for name in sorted(os.listdir(rd)):
            w = os.path.join(rd, name)
            if not os.path.isfile(os.path.join(w, "meta")):
                continue
            meta = read_meta(os.path.join(w, "meta"))
            pkg, _, pr = name.rpartition("-")
            wall, start = float(meta["wall"]), float(meta["start"])
            ph, lines = phases(os.path.join(w, "run.log"), start, wall)
            row = {"pkg": pkg, "pr": pr, "round": rnd, "variant": variant, "exit": int(meta["exit"]), "wall": wall,
                   "load0": meta.get("load1_before"), "load1": meta.get("load1_after"),
                   "capped": meta["exit"] == "124", "phases": ph}
            row["diff"] = diff_size(repos, pkg, meta["base"], meta["head"])
            res = os.path.join(w, "results.jsonl")
            header = None
            if os.path.exists(res):
                header, end, c = outcomes(res)
            if header is None and os.path.exists(res):
                stopped = [json.loads(x) for x in open(res) if '"stopped"' in x]
                row["tested"] = 0
                row["ended"] = (f'stopped at {stopped[-1].get("step")}: {stopped[-1].get("reason")}, '
                                f'{stopped[-1].get("failedTestCount", 0)} tests failed') if stopped else "no header"
            elif header is not None:
                row.update(c)
                row["discovered"] = header.get("mutantsDiscovered")
                row["dropped"] = header.get("mutantsDropped", 0)
                row["not_covered"] = len(header.get("mutantsNotCovered", []))
                row["workers"] = header.get("workers")
                row["timeout_s"] = header.get("timeoutSeconds")
                row["baseline_s"] = header.get("baselineSeconds")
                row["testrun_s"] = header.get("testRunSeconds")
                row["coverage"] = (header.get("coverage") or {}).get("percent")
                row["stops_first"] = header.get("stopsAtFirstFailure")
                row["direct"] = header.get("testBundlesRunDirectly", False)
                row["files_lines"] = sum(1 for f in header.get("since", {}).get("files", []) if "lines" in f)
                row["ended"] = end.get("reason") if end else "no end line"
                row["test_duration"] = end.get("testDurationSeconds") if end else None
            else:
                row["tested"] = 0
                note = [t.strip() for _, t in lines if "nothing" in t.lower() or "no mutant" in t.lower()
                        or "No Swift" in t or "leave none" in t]
                row["ended"] = note[-1] if note else "no results file"
            t2, hbt, src = tier2(tier2_dirs, pkg, pr)
            row["tier2"], row["head_bt"], row["tier2_src"] = t2, hbt, src
            rows.append(row)

    print("### Per run\n")
    print("Seconds of wall time. Diff = production Swift under `Sources/` (files, +/− lines, hunks). "
          "Mutants: discovered on changed lines (after coverage dropped those no test reaches), not covered "
          "(left out by the coverage run, read from `results.jsonl`'s header list `mutantsNotCovered`; "
          "not a tested outcome), dropped (no place for a switch, or an `#if` leaves them out), tested. "
          "Outcomes of the tested: killed / survived / code never ran (`activated: false`) / timed out / "
          "build errors; score = killed ÷ (killed + "
          "survived + timed out), as SwiftMutator counts it. Ratios use E94's timing block of a "
          "fresh Tier 2 run of the same PR: head build+test (H) and Tier 2 total (T2).\n")
    print("| PR | Round | Diff | Discovered | Not covered | Dropped | Tested | K / S / NR / T / B | Score | Workers | "
          "Timeout (s) | Wall (s) | Load before / after | H (s) | T2 (s) | Wall ÷ H | Wall ÷ T2 | (T2 + wall) ÷ H | Ended |")
    print("|" + "---|" * 19)
    for r in rows:
        d = r["diff"]
        kstb = "–"
        score = "–"
        if r["tested"]:
            kstb = (f'{r["killed"]} / {r["survived"]} / {r["not_covered_run"]} / {r["timeout"]} / '
                    f'{r["build_error"]}')
            denom = r["killed"] + r["survived"] + r["timeout"]
            score = f'{100 * r["killed"] / denom:.0f}%' if denom else "–"
        h, t2 = r["head_bt"], r["tier2"]
        print(f'| {r["pkg"]} {r["pr"]} | {r["round"]} | {d[0]} files, +{d[1]} −{d[2]}, {d[3]} hunks | '
              f'{fmt(r.get("discovered"))} | {fmt(r.get("not_covered"))} | {fmt(r.get("dropped"))} | {r["tested"]} | '
              f'{kstb} | {score} | {fmt(r.get("workers"))} | {fmt(r.get("timeout_s"), 0)} | {r["wall"]:.1f} | '
              f'{r["load0"]} / {r["load1"]} | {fmt(h)} | {fmt(t2)} | '
              f'{fmt(r["wall"] / h if h else None, 2)} | {fmt(r["wall"] / t2 if t2 else None, 2)} | '
              f'{fmt((t2 + r["wall"]) / h if h and t2 else None, 2)} | {r["ended"]}{" (capped)" if r["capped"] else ""} |')

    print("\n### Where the time goes\n")
    print("Seconds, from the epoch time `run.sh` puts before each output line. Setup = start-up and "
          "SwiftMutator's `git diff`; coverage = its instrumented build + test run; baseline = the build with every "
          "mutant's switch compiled in, the baseline test run, the timed run and worker set-up "
          "(`baselineSeconds` is the build + test part); mutants = from the baseline's end to the last result; "
          "report = writing the reports and exiting. Mutant s = the tested mutants' `durationSeconds` summed "
          "(they overlap across workers).\n")
    print("| PR | Round | Setup | Copy | Coverage | Discovery | Baseline | (baselineSeconds) | Timed run | Mutants | "
          "Report | Mutant s (sum) | Reruns | Kills with every failing test named |")
    print("|" + "---|" * 14)
    for r in rows:
        p = r["phases"]
        kc = f'{r["kill_complete"]} of {r["killed"]}' if r["tested"] else "–"
        print(f'| {r["pkg"]} {r["pr"]} | {r["round"]} | {fmt(p["setup"])} | {fmt(p["copy"])} | {fmt(p["coverage"])} | '
              f'{fmt(p["discovery"])} | {fmt(p["baseline"])} | {fmt(r.get("baseline_s"))} | {fmt(r.get("testrun_s"), 2)} | '
              f'{fmt(p["mutants"])} | {fmt(p["report"])} | {fmt(r.get("mutant_seconds"))} | {fmt(r.get("reruns"))} | {kc} |')

    def stat(values, digits=2):
        values = [v for v in values if v is not None]
        if not values:
            return "–"
        return f"{fmt(median(values), digits)} / {fmt(nearest_rank(values, 0.9), digits)} (n={len(values)})"

    figures = [
        ("Wall (s)", lambda r: r["wall"], 1),
        ("Mutants tested", lambda r: r["tested"], 1),
        ("Coverage run (s)", lambda r: r["phases"]["coverage"], 1),
        ("Baseline phase (s)", lambda r: r["phases"]["baseline"], 1),
        ("Mutant phase (s)", lambda r: r["phases"]["mutants"], 1),
        ("Wall ÷ head build+test", lambda r: r["wall"] / r["head_bt"] if r["head_bt"] else None, 2),
        ("Coverage run ÷ head build+test",
         lambda r: r["phases"]["coverage"] / r["head_bt"] if r["head_bt"] and r["phases"]["coverage"] else None, 2),
        ("Baseline phase ÷ head build+test",
         lambda r: r["phases"]["baseline"] / r["head_bt"] if r["head_bt"] and r["phases"]["baseline"] else None, 2),
        ("Mutant phase ÷ head build+test",
         lambda r: r["phases"]["mutants"] / r["head_bt"] if r["head_bt"] and r["phases"]["mutants"] else None, 2),
        ("Wall ÷ Tier 2", lambda r: r["wall"] / r["tier2"] if r["tier2"] else None, 2),
        ("Tier 2 ÷ head build+test (SM-8)", lambda r: r["tier2"] / r["head_bt"] if r["head_bt"] and r["tier2"] else None, 2),
        ("(Tier 2 + mutation) ÷ head build+test",
         lambda r: (r["tier2"] + r["wall"]) / r["head_bt"] if r["head_bt"] and r["tier2"] else None, 2),
        ("Seconds per tested mutant (mutant phase ÷ tested)",
         lambda r: r["phases"]["mutants"] / r["tested"] if r["tested"] and r["phases"]["mutants"] else None, 2),
    ]

    # (a) One observation per PR, as TDR would run it: the config variant where the PR has one
    # (a SwiftPM test command for a package with an Xcode workspace; skipped tests that fail at the
    # head), else SwiftMutator's defaults; the PR's figure is the median of its rounds.
    by_pr = {}
    for r in rows:
        by_pr.setdefault((r["pkg"], r["pr"]), []).append(r)
    per_pr = []
    for key, rs in sorted(by_pr.items()):
        chosen = [r for r in rs if r["variant"] == "config"] or [r for r in rs if r["variant"] == "default"]
        per_pr.append(chosen)

    def pr_values(f, prs):
        out = []
        for rs in prs:
            v = [f(r) for r in rs]
            v = [x for x in v if x is not None]
            out.append(median(v) if v else None)
        return out

    with_mutants = [rs for rs in per_pr if any(r["tested"] for r in rs)]
    print("\n### Over the PRs, as TDR would run it\n")
    print("One observation per PR: the median of its rounds, in the configuration TDR would pass "
          "(the config variant where there is one, else SwiftMutator's defaults). Median / nearest-rank p90, "
          "with n = PRs.\n")
    print("| Figure | All PRs | PRs with mutants tested |")
    print("|---|---|---|")
    for label, f, digits in figures:
        print(f"| {label} | {stat(pr_values(f, per_pr), digits)} | {stat(pr_values(f, with_mutants), digits)} |")

    default = [r for r in rows if r["variant"] == "default"]
    tested = [r for r in default if r["tested"]]
    print("\n### Over the runs, SwiftMutator's defaults\n")
    print("Every default-configuration run is one observation (two rounds of each PR). Median / nearest-rank "
          "p90, with n = runs. \"All runs\" includes runs that found nothing to test and the baseline that failed.\n")
    print("| Figure | All runs | Runs that tested mutants |")
    print("|---|---|---|")
    for label, f, digits in figures:
        print(f"| {label} | {stat([f(r) for r in default], digits)} | {stat([f(r) for r in tested], digits)} |")


if __name__ == "__main__":
    main()
