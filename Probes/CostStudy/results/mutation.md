# Changed-line mutation cost (M0, issue #17: TK-13, SW-33, TQ-4, TQ-7, §7.11)

Probe: `Probes/CostStudy/mutation/` (README there). A pilot on a convenience sample: the ten merged
PRs of the M0 real-repository run (`docs/m0-real-repo-run.md`) that have a fresh Tier 2 report with
E94's timing block, from 9 repositories (argument-parser twice, 933 and 961), one machine, one
toolchain. It is **not** the M0 row's subsample of VA-7's tuning split, and no figure here is a
corpus figure.

| Item | Value |
|---|---|
| Machine | Apple M1, 8 cores (4 performance, 4 efficiency), 16 GB, macOS 27.3 (26C5047e), shared with other jobs |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1, clang-2100.3.34.1) |
| Provider | SwiftMutator `9d7c9fc` (`--version` 0.1.0), release build, binary SHA-256 `35fa7407…3517` |
| Command | `swift-mutator run --since <base> --changed-lines --skip-update-check -o report.txt --report json:report.json`, from a fresh local clone of the head (merge commit); `<base>` = its first parent, revid's base |
| Configuration | SwiftMutator's defaults (no `muter.conf.yml`: what `init` would write; 11 default operators; default workers, time limits, coverage). Variants: `configs/` (below) |
| Cap | 45 min per run (SIGINT); no run came near it (longest 225 s) |
| Rounds | Two rounds of every PR with the defaults (round 2 in reverse order); two of each config variant; one full-kill-list run of each PR with mutants. One run at a time |
| Date | 2026-12-02, 12:18–13:04 local |
| Load | 1-minute load average before each run: median 3.54, p90 3.88, max 3.95 (n=30); after: median 3.88, p90 5.85, max 7.83. The driver waited up to 90 s for it to fall below 4 (11 of 30 runs waited). The machine was shared |
| Tier 2 reference | E94's `timing` of a fresh `revid pr --format json` per PR: six from the coverage probe's `tier2.sh` (2026-12-02, revid at `30354c6`), four from the v3 reruns (2026-12-01). H = E94's head build+test (R11's resolution, first build and own tests, fresh build directory, SwiftPM caches warm); T2 = its total. Each is a single observation, from another time of day than the mutation runs. argument-parser 933's v3 run held a 9 s thermal sleep inside R11's build, so its H (46.6 s) and T2 (88.8 s) each carry 9 s; the tables below use them unadjusted, and the prose gives the adjusted figures where they move |

Figures: seconds of wall time; "median / p90 (n=…)", p90 the nearest rank (with n=6 the p90 is the
maximum). "As TDR would run it" takes one observation per PR (median of its rounds) in the
configuration revid would pass for TQ-4: SwiftPM's `swift test` for swift-custom-dump (whose top
folder holds `CustomDump.xcworkspace`, so SwiftMutator's own guess was xcodebuild) and
argument-parser 961 with its 22 head-failing tests skipped; the defaults for the other eight. That
configuration stops each mutant at its first failure, so it serves TQ-4 but not TQ-7 (see below,
"With TQ-7's configuration").

## What it shows

- **Changed-line mutation cost 0.38× the PR's Tier 2 on the median PR (p90 0.55); no run of the 30
  exceeded 0.66×.** As TDR would run it, a mutation run took 0.38× the Tier 2 run (p90 0.55, n=10
  PRs; 0.40 with 933's sleep taken out), 1.66× a head build+test (p90 2.42), 37.1 s (p90 123.2 s).
  Over the six PRs with mutants to test: 0.44× Tier 2 (p90 0.55), 2.03× H (p90 8.02), 68.5 s (p90
  209.4 s). The 0.66× maximum is a single full-kill-list run (numerics 352). Service-lifecycle 250's
  ratio leans on a Tier 2 that is about 87 % hang time (R01: 497.5 s of 563.9 s, four 120 s watchdog
  TIMEOUTs); against its Tier 2 without them (about 70–75 s) its mutation run (206–225 s) would be
  about 3×, so the "0.66× maximum" and the n=6 p90s hold only with that hang counted.
- **(Tier 2 + mutation) ÷ H is its own figure, not SM-8.** SM-8 is Tier 2 ÷ head build+test, without
  and with coverage; mutation is not part of Tier 2. Here Tier 2 ÷ H was 4.16× (p90 8.09, n=10) and
  (Tier 2 + mutation) ÷ H 5.90× (p90 9.62). The matrix alone sits inside NFR-15's plausible 2–5×
  range on the median; with mutation it is past its top. No NFR-15 verdict can be drawn from either:
  H has warm SwiftPM caches, not NFR-15's cold build, and NFR-15 is a budget on Tier 2 alone.
  VA-2's 5× line likewise applies to Tier 2 alone.
- **Two build-and-test passes dominate the run; the mutants themselves cost seconds.** SwiftMutator
  builds and tests the head twice before the first mutant: its coverage run (0.84× H, p90 1.01) and
  its baseline phase, which builds with every mutant's switch compiled in, runs the baseline tests
  and a timed run (0.92× H, p90 1.33, n=6; numerics' 11.8 s timed run is part of its 33.4 s phase).
  Testing the mutants took 0.07× H (median 2.8 s, n=6), at 0.28 s per mutant with SwiftMutator's
  SwiftPM defaults: the test bundles run directly, one build shared by up to 4 workers, and each run
  stops at its first failed test. A configuration that passes test-skip arguments changes that:
  argument-parser 961's skip config ran `swift test` serially on one worker without direct bundle
  runs (`testBundlesRunDirectly` null, workers 1), 2.1 s per mutant (8.3 s for 4). PRs with more
  mutants under such a configuration would cost more.
- **Timeouts are the exception.** In service-lifecycle 250, 4 or 5 of 7 mutants hang the async
  tests (a negated graceful-shutdown condition, a flipped flag), each stopped at the default limit
  (23–26 s = 5× the timed test run, +1× per extra worker) and rerun once at lower load. Its mutant
  phase took 157–175 s, 6.0–6.7× H, and the run 206–225 s (7.9–8.6× H). One of the hung mutants was
  killed on its rerun in round 1 and timed out again in round 2, so the timeout verdicts are not
  stable.
- **Few mutants land on changed lines.** 37 mutants over 10 PRs: 0, 2, 2, 4, 7, 10 and 12 per PR (the
  four 0s are http-types 155, system 367, async-algorithms 451 and argument-parser 933). No mutant was
  dropped or failed to compile. Four PRs had nothing on changed lines: 933 changes doc comments only;
  367's Swift changes are `import` attributes and Windows-only code; 451 replaces `self.state =
  .finished` with `self.state = .upstreamFailure(error:)`; 155 adds a `switch` over a new enum and
  moves two assignments. None of the 11 operators rewrites an assignment's value or a `switch` case.
  Those runs still paid for the coverage run (10–39 s, 0.74–1.17× H with 933's sleep taken out;
  0.66 unadjusted) before SwiftMutator found nothing to mutate and exited 0 with no report, as SW-33's
  row expects ("mutation: nothing on changed lines").
- **"Not covered" did not appear as SW-33 maps it.** Two more mutants (`Diff.swift:380`
  ReplaceReturnValue in custom-dump 170, `ServiceGroup.swift:114` FlipBooleanLiteral in
  service-lifecycle 250) were dropped by SwiftMutator's coverage run before testing. They appear only
  in `results.jsonl`'s header list `mutantsNotCovered`, not as results and not in the JSON report's
  `notCovered` count (0 in every run). No tested mutant had `activated: false`. SW-33 maps "not
  covered" from `activated: false`, so it would miss them: the core would also have to read the
  header list to show them as "no test reached it".
- **Verdicts.** Of the 37 mutants tested (as TDR would run it), 29 were killed in round 1 and 28
  in round 2, 4 survived and 4–5 timed out, all the timeouts in service-lifecycle 250 (961 4 of 4
  killed, 248 11 of 12, 170 9 of 10, 522 2 of 2, 352 2 of 2, 250 1 or 0 of 7). The survivors: `CasePathableMacro.swift:33` `==` → `!=` (case-paths 248), `Diff.swift:374` `>` → `!=`
  (custom-dump 170), and two in service-lifecycle 250 (`ServiceGroup.swift:139` `false` → `true`,
  `:197` a removed line). The verdicts were the same in both rounds except 250's timeout above.
- **TQ-7 (killing tests).** Under SwiftMutator's SwiftPM default (`stopAtFirstFailure: true`) every
  kill is marked incomplete (`isComplete: false`, ended by `stoppedAtFailedTest`): 0 of 57 kills in
  the 12 SwiftPM runs with that default. The names recorded are all the tests that failed before the
  stop (1 to 12 per kill; `failedTestCount` equals the number of `killedBy` names in all 57), but
  tests after the stop never ran, so TQ-7 would count all 57 under "killing tests not all named". The
  two xcodebuild runs of custom-dump 170 (xcodebuild runs don't stop) were complete, 18 of 18. With
  `stopAtFirstFailure: false` (one run per PR, single observations), 25 of 28 kills were complete; the
  other 3 had more than the 20-name cap (184 and 190 in argument-parser 961, 22 in case-paths 248).
  Against the median of the same PR's two stopping runs, the mutant phase took +0.4 s (522), +0.6 s
  (170), +2.5 s (248), +8.0 s (961) and +12.0 s (352, whose whole suite takes about 12 s per mutant),
  and the whole run +0.1, +1.1, +4.3, +6.9 and +11.9 s. Service-lifecycle 250 (+13.8 s mutant
  phase, +15.4 s run) is left out of that range: its outcomes are timeout-dominated. The [V] fields
  hold (`killedBy` capped at 20 names, `failedTestCount` uncapped), but TQ-7's name mapping onto ID-1
  keys stays **[U]**: Swift Testing kills carry display names plus `file:line` (`basics()` at
  `CasePathsMacrosSupportTests.swift:26:19`, or a quoted display name), not module or suite paths,
  and XCTest kills read `-[ComplexTests.ElementaryFunctionTests testDouble]`; the join was not
  checked.
- **With TQ-7's configuration** (`stopAtFirstFailure: false` for the six PRs with mutants, single
  observations, the defaults' medians for the other four): wall 37.1 s (p90 127.5), 1.69× H (p90
  2.89), 0.39× Tier 2 (p90 0.57), n=10; over the six PRs with mutants, wall 77.8 s, 0.46× Tier 2
  (p90 0.66).
- **What revid would have to pass.** (1) A baseline that fails stops SwiftMutator (exit 3): at
  argument-parser 961's head, 22 doc-generation tests fail under plain `swift test` (they read plugin
  executables a plain build does not make), so the default run tested nothing in 61 s (n=2); revid's
  matrix ran on the same head with those tests failing. (2) A package with an Xcode workspace at its
  top gets an xcodebuild configuration: custom-dump 170 then took 70–76 s against 29 s with `swift
  test` (about 2.5×, 2.4–2.6× per round; same 10 verdicts). Roughly half of the gap is xcodebuild's
  setup and discovery queries (about 20 s) and half the one-worker mutant phase (21.7 s against 1.4 s).
  Both need a `muter.conf.yml` from revid (`configs/`).

**§7.11's question.** Its decision rule is not numeric. Against the matrix's own cost, on these ten
PRs changed-line mutation cost 0.38× a Tier 2 run (p90 0.55, never above 0.66 in any of the 30 runs,
with service-lifecycle 250's hang-dominated Tier 2 counted) and 1.66× a head build+test (p90 2.42),
most of it SwiftMutator's own coverage and baseline passes, and a PR whose mutants hang its tests
pays up to 6–7× H in timeouts. Changed-line mutation is not costly next to the matrix; whether that
is "cheap enough" to pull TK-13, TQ-4 and SW-33 forward to M3 is the M0 exit decision §7.11 names,
and these figures are a single-machine pilot for it, not corpus figures. The M0 row's subsample
measurement on VA-7's tuning split, and VA-7's mutation-score [U], are still open. Not measured:
whether SwiftMutator could reuse revid's head build or coverage (each of its two passes is about one
H, so reuse would remove most of its cost), `--skip-coverage`, and the cost on PRs with larger
production diffs (the largest here is +35 −10 lines).

### Per run

Seconds of wall time. Diff = production Swift under `Sources/` (files, +/− lines, hunks). Mutants: discovered on changed lines (after coverage dropped those no test reaches), not covered (left out by the coverage run, read from `results.jsonl`'s header list `mutantsNotCovered`; not a tested outcome), dropped (no place for a switch, or an `#if` leaves them out), tested. Outcomes of the tested: killed / survived / code never ran (`activated: false`) / timed out / build errors; score = killed ÷ (killed + survived + timed out), as SwiftMutator counts it. Ratios use E94's timing block of a fresh Tier 2 run of the same PR: head build+test (H) and Tier 2 total (T2).

| PR | Round | Diff | Discovered | Not covered | Dropped | Tested | K / S / NR / T / B | Score | Workers | Timeout (s) | Wall (s) | Load before / after | H (s) | T2 (s) | Wall ÷ H | Wall ÷ T2 | (T2 + wall) ÷ H | Ended |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-argument-parser 933 | 1 | 2 files, +7 −7, 6 hunks | – | – | – | 0 | – | – | – | – | 35.5 | 3.92 / 5.09 | 46.6 | 88.8 | 0.76 | 0.40 | 2.67 | ℹ️ No mutant is on a line added or changed since the merge base of 41a7ff2 and HEAD (41a7ff2), so there is nothing to mutate. |
| swift-argument-parser 961 | 1 | 1 files, +8 −3, 3 hunks | – | – | – | 0 | – | – | – | – | 60.8 | 3.05 / 4.91 | 34.1 | 174.5 | 1.78 | 0.35 | 6.90 | stopped at baseline: failed, 22 tests failed |
| swift-async-algorithms 451 | 1 | 1 files, +3 −3, 1 hunks | – | – | – | 0 | – | – | – | – | 41.0 | 3.65 / 3.85 | 33.3 | 162.7 | 1.23 | 0.25 | 6.12 | ℹ️ No mutant is on a line added or changed since the merge base of d9c2681 and HEAD (d9c2681), so there is nothing to mutate. |
| swift-case-paths 248 | 1 | 1 files, +22 −15, 12 hunks | 12 | 0 | 0 | 12 | 11 / 1 / 0 / 0 / 0 | 92% | 4 | 20 | 122.7 | 1.98 / 4.85 | 66.9 | 224.7 | 1.83 | 0.55 | 5.19 | finished |
| swift-custom-dump 170 | 1 | 2 files, +17 −8, 7 hunks | 10 | 1 | 0 | 10 | 9 / 1 / 0 / 0 / 0 | 90% | 1 | 20 | 75.6 | 3.79 / 5.51 | 19.2 | 155.4 | 3.94 | 0.49 | 12.02 | finished |
| swift-http-types 155 | 1 | 1 files, +17 −3, 3 hunks | – | – | – | 0 | – | – | – | – | 12.3 | 2.64 / 2.57 | 12.1 | 41.6 | 1.01 | 0.30 | 4.44 | ℹ️ No mutant is on a line added or changed since the merge base of 46573d5 and HEAD (46573d5), so there is nothing to mutate. |
| swift-log 522 | 1 | 1 files, +14 −0, 2 hunks | 2 | 0 | 0 | 2 | 2 / 0 / 0 / 0 / 0 | 100% | 2 | 20 | 23.1 | 3.29 / 3.90 | 12.6 | 49.5 | 1.83 | 0.47 | 5.76 | finished |
| swift-numerics 352 | 1 | 1 files, +9 −3, 3 hunks | 2 | 0 | 0 | 2 | 2 / 0 / 0 / 0 / 0 | 100% | 2 | 71 | 61.1 | 2.57 / 3.05 | 25.4 | 111.6 | 2.41 | 0.55 | 6.81 | finished |
| swift-service-lifecycle 250 | 1 | 1 files, +35 −10, 9 hunks | 7 | 1 | 0 | 7 | 1 / 2 / 0 / 4 / 0 | 14% | 4 | 26 | 205.7 | 3.22 / 1.98 | 26.1 | 563.9 | 7.88 | 0.36 | 29.47 | finished |
| swift-system 367 | 1 | 3 files, +13 −13, 11 hunks | – | – | – | 0 | – | – | – | – | 15.3 | 3.66 / 3.22 | 18.2 | 40.2 | 0.84 | 0.38 | 3.05 | ℹ️ No mutant is on a line added or changed since the merge base of 6a63f08 and HEAD (6a63f08), so there is nothing to mutate. |
| swift-argument-parser 933 | 2 | 2 files, +7 −7, 6 hunks | – | – | – | 0 | – | – | – | – | 32.6 | 2.20 / 3.53 | 46.6 | 88.8 | 0.70 | 0.37 | 2.61 | ℹ️ No mutant is on a line added or changed since the merge base of 41a7ff2 and HEAD (41a7ff2), so there is nothing to mutate. |
| swift-argument-parser 961 | 2 | 1 files, +8 −3, 3 hunks | – | – | – | 0 | – | – | – | – | 61.2 | 3.95 / 4.91 | 34.1 | 174.5 | 1.80 | 0.35 | 6.92 | stopped at baseline: failed, 22 tests failed |
| swift-async-algorithms 451 | 2 | 1 files, +3 −3, 1 hunks | – | – | – | 0 | – | – | – | – | 39.5 | 3.17 / 4.83 | 33.3 | 162.7 | 1.19 | 0.24 | 6.07 | ℹ️ No mutant is on a line added or changed since the merge base of d9c2681 and HEAD (d9c2681), so there is nothing to mutate. |
| swift-case-paths 248 | 2 | 1 files, +22 −15, 12 hunks | 12 | 0 | 0 | 12 | 11 / 1 / 0 / 0 / 0 | 92% | 4 | 20 | 123.8 | 2.72 / 7.83 | 66.9 | 224.7 | 1.85 | 0.55 | 5.21 | finished |
| swift-custom-dump 170 | 2 | 2 files, +17 −8, 7 hunks | 10 | 1 | 0 | 10 | 9 / 1 / 0 / 0 / 0 | 90% | 1 | 20 | 69.9 | 3.53 / 3.17 | 19.2 | 155.4 | 3.64 | 0.45 | 11.73 | finished |
| swift-http-types 155 | 2 | 1 files, +17 −3, 3 hunks | – | – | – | 0 | – | – | – | – | 12.2 | 3.63 / 3.38 | 12.1 | 41.6 | 1.00 | 0.29 | 4.43 | ℹ️ No mutant is on a line added or changed since the merge base of 46573d5 and HEAD (46573d5), so there is nothing to mutate. |
| swift-log 522 | 2 | 1 files, +14 −0, 2 hunks | 2 | 0 | 0 | 2 | 2 / 0 / 0 / 0 / 0 | 100% | 2 | 20 | 21.8 | 3.38 / 6.49 | 12.6 | 49.5 | 1.73 | 0.44 | 5.65 | finished |
| swift-numerics 352 | 2 | 1 files, +9 −3, 3 hunks | 2 | 0 | 0 | 2 | 2 / 0 / 0 / 0 / 0 | 100% | 2 | 73 | 61.8 | 3.88 / 3.63 | 25.4 | 111.6 | 2.44 | 0.55 | 6.84 | finished |
| swift-service-lifecycle 250 | 2 | 1 files, +35 −10, 9 hunks | 7 | 1 | 0 | 7 | 0 / 2 / 0 / 5 / 0 | 0% | 4 | 23 | 213.2 | 3.87 / 2.04 | 26.1 | 563.9 | 8.16 | 0.38 | 29.76 | finished |
| swift-system 367 | 2 | 3 files, +13 −13, 11 hunks | – | – | – | 0 | – | – | – | – | 15.3 | 2.04 / 2.20 | 18.2 | 40.2 | 0.84 | 0.38 | 3.05 | ℹ️ No mutant is on a line added or changed since the merge base of 6a63f08 and HEAD (6a63f08), so there is nothing to mutate. |
| swift-argument-parser 961 | 1 (config) | 1 files, +8 −3, 3 hunks | 4 | 0 | 0 | 4 | 4 / 0 / 0 / 0 / 0 | 100% | 1 | 20 | 75.0 | 3.13 / 5.88 | 34.1 | 174.5 | 2.20 | 0.43 | 7.32 | finished |
| swift-custom-dump 170 | 1 (config) | 2 files, +17 −8, 7 hunks | 10 | 1 | 0 | 10 | 9 / 1 / 0 / 0 / 0 | 90% | 4 | 20 | 29.3 | 3.78 / 3.29 | 19.2 | 155.4 | 1.53 | 0.19 | 9.61 | finished |
| swift-argument-parser 961 | 2 (config) | 1 files, +8 −3, 3 hunks | 4 | 0 | 0 | 4 | 4 / 0 / 0 / 0 / 0 | 100% | 1 | 20 | 75.9 | 3.88 / 5.85 | 34.1 | 174.5 | 2.23 | 0.43 | 7.35 | finished |
| swift-custom-dump 170 | 2 (config) | 2 files, +17 −8, 7 hunks | 10 | 1 | 0 | 10 | 9 / 1 / 0 / 0 / 0 | 90% | 4 | 20 | 29.5 | 3.80 / 4.58 | 19.2 | 155.4 | 1.54 | 0.19 | 9.62 | finished |
| swift-argument-parser 961 | 1 (full kill list) | 1 files, +8 −3, 3 hunks | 4 | 0 | 0 | 4 | 4 / 0 / 0 / 0 / 0 | 100% | 1 | 20 | 82.3 | 2.52 / 4.65 | 34.1 | 174.5 | 2.41 | 0.47 | 7.54 | finished |
| swift-case-paths 248 | 1 (full kill list) | 1 files, +22 −15, 12 hunks | 12 | 0 | 0 | 12 | 11 / 1 / 0 / 0 / 0 | 92% | 4 | 20 | 127.5 | 3.93 / 4.65 | 66.9 | 224.7 | 1.90 | 0.57 | 5.26 | finished |
| swift-custom-dump 170 | 1 (full kill list) | 2 files, +17 −8, 7 hunks | 10 | 1 | 0 | 10 | 9 / 1 / 0 / 0 / 0 | 90% | 4 | 20 | 30.5 | 3.15 / 5.54 | 19.2 | 155.4 | 1.59 | 0.20 | 9.68 | finished |
| swift-log 522 | 1 (full kill list) | 1 files, +14 −0, 2 hunks | 2 | 0 | 0 | 2 | 2 / 0 / 0 / 0 / 0 | 100% | 2 | 20 | 22.6 | 3.57 / 3.54 | 12.6 | 49.5 | 1.79 | 0.46 | 5.72 | finished |
| swift-numerics 352 | 1 (full kill list) | 1 files, +9 −3, 3 hunks | 2 | 0 | 0 | 2 | 2 / 0 / 0 / 0 / 0 | 100% | 2 | 71 | 73.3 | 3.54 / 3.15 | 25.4 | 111.6 | 2.89 | 0.66 | 7.29 | finished |
| swift-service-lifecycle 250 | 1 (full kill list) | 1 files, +35 −10, 9 hunks | 7 | 1 | 0 | 7 | 0 / 2 / 0 / 5 / 0 | 0% | 4 | 24 | 224.8 | 3.76 / 2.30 | 26.1 | 563.9 | 8.61 | 0.40 | 30.20 | finished |

### Where the time goes

Seconds, from the epoch time `run.sh` puts before each output line. Setup = start-up and SwiftMutator's `git diff`; coverage = its instrumented build + test run; baseline = the build with every mutant's switch compiled in, the baseline test run, the timed run and worker set-up (`baselineSeconds` is the build + test part); mutants = from the baseline's end to the last result; report = writing the reports and exiting. Mutant s = the tested mutants' `durationSeconds` summed (they overlap across workers).

| PR | Round | Setup | Copy | Coverage | Discovery | Baseline | (baselineSeconds) | Timed run | Mutants | Report | Mutant s (sum) | Reruns | Kills with every failing test named |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-argument-parser 933 | 1 | 0.2 | 1.2 | 33.3 | 0.7 | – | – | – | – | – | – | – | – |
| swift-argument-parser 961 | 1 | 0.3 | 0.9 | 30.3 | 0.8 | 28.6 | – | – | – | – | – | – | – |
| swift-async-algorithms 451 | 1 | 0.2 | 0.9 | 39.1 | 0.8 | – | – | – | – | – | – | – | – |
| swift-case-paths 248 | 1 | 0.2 | 1.3 | 52.4 | 0.8 | 63.9 | 60.3 | 1.47 | 4.1 | 0.0 | 15.5 | 0 | 0 of 11 |
| swift-custom-dump 170 | 1 | 5.8 | 0.1 | 17.7 | 16.2 | 14.2 | 11.3 | 2.77 | 21.7 | 0.0 | 21.6 | 0 | 9 of 9 |
| swift-http-types 155 | 1 | 0.2 | 1.0 | 10.3 | 0.8 | – | – | – | – | – | – | – | – |
| swift-log 522 | 1 | 0.2 | 0.8 | 10.8 | 0.9 | 10.3 | 8.3 | 0.48 | 0.1 | 0.0 | 0.2 | 0 | 0 of 2 |
| swift-numerics 352 | 1 | 0.2 | 0.8 | 25.5 | 0.8 | 33.4 | 20.1 | 11.76 | 0.4 | 0.0 | 0.9 | 0 | 0 of 2 |
| swift-service-lifecycle 250 | 1 | 0.2 | 0.7 | 23.2 | 0.8 | 23.5 | 18.5 | 3.22 | 157.1 | 0.0 | 111.7 | 5 | 0 of 1 |
| swift-system 367 | 1 | 0.2 | 0.8 | 13.5 | 0.8 | – | – | – | – | – | – | – | – |
| swift-argument-parser 933 | 2 | 0.2 | 0.9 | 30.8 | 0.8 | – | – | – | – | – | – | – | – |
| swift-argument-parser 961 | 2 | 0.2 | 1.0 | 30.3 | 0.8 | 28.9 | – | – | – | – | – | – | – |
| swift-async-algorithms 451 | 2 | 0.2 | 0.9 | 37.5 | 0.8 | – | – | – | – | – | – | – | – |
| swift-case-paths 248 | 2 | 0.2 | 0.9 | 53.5 | 0.8 | 64.2 | 60.6 | 1.46 | 4.1 | 0.0 | 16.1 | 0 | 0 of 11 |
| swift-custom-dump 170 | 2 | 5.3 | 0.1 | 12.9 | 15.2 | 14.7 | 10.8 | 3.75 | 21.8 | 0.0 | 21.8 | 0 | 9 of 9 |
| swift-http-types 155 | 2 | 0.2 | 1.0 | 10.2 | 0.7 | – | – | – | – | – | – | – | – |
| swift-log 522 | 2 | 0.2 | 0.8 | 10.1 | 0.7 | 9.7 | 7.8 | 0.48 | 0.1 | 0.1 | 0.2 | 0 | 0 of 2 |
| swift-numerics 352 | 2 | 0.2 | 0.7 | 25.6 | 0.8 | 34.0 | 20.3 | 12.23 | 0.4 | 0.0 | 0.9 | 0 | 0 of 2 |
| swift-service-lifecycle 250 | 2 | 0.2 | 0.8 | 23.2 | 0.8 | 23.1 | 18.4 | 2.94 | 165.0 | 0.0 | 123.8 | 5 | 0 of 0 |
| swift-system 367 | 2 | 0.2 | 0.9 | 13.5 | 0.7 | – | – | – | – | – | – | – | – |
| swift-argument-parser 961 | 1 (config) | 0.2 | 1.0 | 30.4 | 0.8 | 34.3 | 29.1 | 3.88 | 8.3 | 0.0 | 8.3 | 0 | 0 of 4 |
| swift-custom-dump 170 | 1 (config) | 0.2 | 0.8 | 15.1 | 1.0 | 10.7 | 8.6 | 0.50 | 1.4 | 0.1 | 4.7 | 0 | 0 of 9 |
| swift-argument-parser 961 | 2 (config) | 0.2 | 1.0 | 30.7 | 0.8 | 34.8 | 29.6 | 3.89 | 8.3 | 0.1 | 8.3 | 0 | 0 of 4 |
| swift-custom-dump 170 | 2 (config) | 0.2 | 0.8 | 15.3 | 1.0 | 10.7 | 8.6 | 0.50 | 1.4 | 0.1 | 4.7 | 0 | 0 of 9 |
| swift-argument-parser 961 | 1 (full kill list) | 0.2 | 0.9 | 30.0 | 0.8 | 34.1 | 29.0 | 3.87 | 16.3 | 0.0 | 16.2 | 0 | 2 of 4 |
| swift-case-paths 248 | 1 (full kill list) | 0.2 | 1.0 | 53.7 | 0.8 | 65.2 | 61.6 | 1.46 | 6.6 | 0.0 | 25.0 | 0 | 10 of 11 |
| swift-custom-dump 170 | 1 (full kill list) | 0.2 | 0.7 | 15.2 | 1.0 | 11.4 | 9.2 | 0.51 | 2.0 | 0.0 | 6.6 | 0 | 9 of 9 |
| swift-log 522 | 1 (full kill list) | 0.2 | 0.8 | 10.4 | 0.7 | 9.9 | 8.0 | 0.48 | 0.5 | 0.1 | 1.0 | 0 | 2 of 2 |
| swift-numerics 352 | 1 (full kill list) | 0.2 | 0.7 | 25.0 | 0.8 | 34.1 | 20.7 | 11.90 | 12.4 | 0.0 | 24.8 | 0 | 2 of 2 |
| swift-service-lifecycle 250 | 1 (full kill list) | 0.2 | 0.7 | 25.0 | 0.8 | 23.2 | 18.4 | 2.96 | 174.8 | 0.0 | 131.3 | 5 | 0 of 0 |

### Over the PRs, as TDR would run it

One observation per PR: the median of its rounds, in the configuration TDR would pass (the config variant where there is one, else SwiftMutator's defaults). Median / nearest-rank p90, with n = PRs.

| Figure | All PRs | PRs with mutants tested |
|---|---|---|
| Wall (s) | 37.1 / 123.2 (n=10) | 68.5 / 209.4 (n=6) |
| Mutants tested | 2.0 / 10.0 (n=10) | 5.5 / 12.0 (n=6) |
| Coverage run (s) | 24.4 / 38.3 (n=10) | 24.4 / 53.0 (n=6) |
| Baseline phase (s) | 28.5 / 64.1 (n=6) | 28.5 / 64.1 (n=6) |
| Mutant phase (s) | 2.8 / 161.1 (n=6) | 2.8 / 161.1 (n=6) |
| Wall ÷ head build+test | 1.66 / 2.42 (n=10) | 2.03 / 8.02 (n=6) |
| Coverage run ÷ head build+test | 0.84 / 1.01 (n=10) | 0.86 / 1.01 (n=6) |
| Baseline phase ÷ head build+test | 0.92 / 1.33 (n=6) | 0.92 / 1.33 (n=6) |
| Mutant phase ÷ head build+test | 0.07 / 6.17 (n=6) | 0.07 / 6.17 (n=6) |
| Wall ÷ Tier 2 | 0.38 / 0.55 (n=10) | 0.44 / 0.55 (n=6) |
| Tier 2 ÷ head build+test (SM-8) | 4.16 / 8.09 (n=10) | 4.76 / 21.59 (n=6) |
| (Tier 2 + mutation) ÷ head build+test | 5.90 / 9.62 (n=10) | 7.08 / 29.61 (n=6) |
| Seconds per tested mutant (mutant phase ÷ tested) | 0.28 / 23.01 (n=6) | 0.28 / 23.01 (n=6) |

### Over the runs, SwiftMutator's defaults

Every default-configuration run is one observation (two rounds of each PR). Median / nearest-rank p90, with n = runs. "All runs" includes runs that found nothing to test and the baseline that failed.

| Figure | All runs | Runs that tested mutants |
|---|---|---|
| Wall (s) | 50.9 / 123.8 (n=20) | 72.8 / 205.7 (n=10) |
| Mutants tested | 1.0 / 10 (n=20) | 7.0 / 12 (n=10) |
| Coverage run (s) | 24.3 / 39.1 (n=20) | 23.2 / 52.4 (n=10) |
| Baseline phase (s) | 26.0 / 63.9 (n=12) | 23.3 / 63.9 (n=10) |
| Mutant phase (s) | 4.1 / 157.1 (n=10) | 4.1 / 157.1 (n=10) |
| Wall ÷ head build+test | 1.79 / 3.94 (n=20) | 2.42 / 7.88 (n=10) |
| Coverage run ÷ head build+test | 0.85 / 1.01 (n=20) | 0.87 / 1.00 (n=10) |
| Baseline phase ÷ head build+test | 0.87 / 1.32 (n=12) | 0.89 / 1.32 (n=10) |
| Mutant phase ÷ head build+test | 0.06 / 6.02 (n=10) | 0.06 / 6.02 (n=10) |
| Wall ÷ Tier 2 | 0.38 / 0.55 (n=20) | 0.48 / 0.55 (n=10) |
| Tier 2 ÷ head build+test (SM-8) | 4.16 / 8.09 (n=20) | 4.40 / 21.59 (n=10) |
| (Tier 2 + mutation) ÷ head build+test | 5.92 / 12.02 (n=20) | 6.82 / 29.47 (n=10) |
| Seconds per tested mutant (mutant phase ÷ tested) | 0.34 / 22.45 (n=10) | 0.34 / 22.45 (n=10) |
