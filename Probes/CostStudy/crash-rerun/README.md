# Crash-rerun cost probe (M0, issue #19: EX-9, SW-19)

Prices EX-9's isolated reruns on real packages. No rerun happened in the M0 real-repository run
(`docs/m0-real-repo-run.md`, Cost), so SW-19's 0.8 s per rerun is the trivial probe's. Here a
Swift Testing test that calls `fatalError` is planted in a test target with many other Swift
Testing tests, and the real `revid pr` runs on the two-commit repository. Results:
`../results/crash-rerun.md`.

What revid did when this was measured (E17, E75; `SwiftArmRunner+Phases.swift`, `CrashAttribution.swift`;
E101 has since replaced the order and the limit, see `docs/m0-measurements.md`, #19): Swift Testing
runs every test in one process, so the trap ends the whole run. Every test the stream shows without
`testEnded` (started or not) is pending. Pending tests are taken in `RunReading`'s order (sorted by
`TestKey.description`, `Module.Suite/name()`), and the first `ArmSettings.isolatedRerunLimit` (100)
are each rerun alone, one `swift test --filter '^<whole runner ID>$'` per test; one that dies alone
is CRASH. The survivors then run together once more; the pending tests past the limit are
UNATTRIBUTED with a warning. CR1 fires when the process died and no alone rerun crashed. E94's
timing block books every `swift test` run while the runner's activity is "rerun" (the alone runs and
the together run) under the arm's `reruns`.

| Script | What it does |
|---|---|
| `make-repo.sh CLONE SHA TARGET DEST [free\|first\|pass]` | Exports CLONE's tree at SHA with `git archive` (the clone is never touched) into a new repository (base commit), then commits `Tests/TARGET/RevidCrashProbeTests.swift` (head commit). `free`: a free function `revidCrashProbe()` that traps, which sorts after every suite test of its module; `first`: `AAACrashProbeTests/traps()`, which sorts before the module's other suites; `pass`: the control, `revidCrashProbe()` without the trap |
| `run.sh REVID REPO OUT LABEL LAST [FIRST]` | `revid pr --package-path REPO --base HEAD~1 --head HEAD --format json`, runs FIRST..LAST one after another; the report, stderr, and one line per run in `OUT/runs.tsv` (exit, wall, 1-minute load and `uptime` before and after) |
| `summarize.py OUT [-x LABEL.i ...] [LABEL ...]` | The tables in `../results/crash-rerun.md`: per run, per arm (R01, R11): own test time (the full-run channels), selection tests, reruns (n, s), repeats, reruns ÷ own tests and ÷ head build+test; medians and nearest-rank p90 per variant (`-x` leaves a run out of them); the planted test's cells, the other rows' cells, CR1 and the warnings |

```bash
R=<scratch>/realrepo/repos
S=<scratch>/m0/crash-rerun
B=.build/release/revid
Probes/CostStudy/crash-rerun/make-repo.sh $R/swift-log b8b0487e6f78f9dfb6f486472926a03ffe0c5660 LoggingTests $S/repos/swift-log
Probes/CostStudy/crash-rerun/make-repo.sh $R/swift-argument-parser 56a2bc5f22e05cce8d3dfddda6112bd7aca01141 ArgumentParserUnitTests $S/repos/swift-argument-parser
Probes/CostStudy/crash-rerun/make-repo.sh $R/swift-log b8b0487e6f78f9dfb6f486472926a03ffe0c5660 LoggingTests $S/repos/swift-log-first first
Probes/CostStudy/crash-rerun/make-repo.sh $R/swift-log b8b0487e6f78f9dfb6f486472926a03ffe0c5660 LoggingTests $S/repos/swift-log-pass pass
Probes/CostStudy/crash-rerun/make-repo.sh $R/swift-argument-parser 56a2bc5f22e05cce8d3dfddda6112bd7aca01141 ArgumentParserUnitTests $S/repos/swift-argument-parser-pass pass
Probes/CostStudy/crash-rerun/run.sh $B $S/repos/swift-log $S/out swift-log 5
Probes/CostStudy/crash-rerun/run.sh $B $S/repos/swift-argument-parser $S/out swift-argument-parser 4
Probes/CostStudy/crash-rerun/run.sh $B $S/repos/swift-log-first $S/out swift-log-first 3
Probes/CostStudy/crash-rerun/run.sh $B $S/repos/swift-log-pass $S/out swift-log-pass 3
Probes/CostStudy/crash-rerun/run.sh $B $S/repos/swift-argument-parser-pass $S/out swift-argument-parser-pass 3
python3 -I Probes/CostStudy/crash-rerun/summarize.py $S/out -x swift-argument-parser.1 \
  swift-log swift-log-first swift-log-pass swift-argument-parser swift-argument-parser-pass
```

The head adds a test, so it is a New row: R01 (base production, head tests) runs it in its
selection, and R11 runs the selection again as R01's pure partner (EX-6), which is where the R11
"selection tests" come from. EX-5 repeats the planted row twice more on R01 and R11 (one
alone run each, booked under `repeats`, not `reruns`).
