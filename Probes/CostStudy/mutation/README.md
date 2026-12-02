# Changed-line mutation cost probe (M0, issue #17)

Prices SW-33's provider, SwiftMutator, in the mode TK-13 and TQ-4 would use it, on merged PRs of the
M0 real-repository run (`docs/m0-real-repo-run.md`), against the same PRs' Tier 2 cost (E94's timing
block). §7.11 asks whether changed-line mutation is cheap enough to pull TK-13, TQ-4 and SW-33 forward
to M3; its decision rule is not numeric, so the results put the cost beside the matrix's own.
Results: `../results/mutation.md`.

What runs, per PR (SW-33's row in §12.9):

- the head is checked out in a fresh local clone (`git clone --no-hardlinks --no-checkout` of the
  real-repository clone, then a detached checkout of the merge commit), so the original clone is
  only read;
- `swift-mutator run --since <base> --changed-lines --skip-update-check -o report.txt
  --report json:report.json`, from the clone, with SwiftMutator's defaults: no `muter.conf.yml`
  (it tests with what `init` would write, `/usr/bin/swift test`), every default operator, the
  default count of workers, default time limits, coverage on. `<base>` is the merge commit's first
  parent, the base revid used, so the merge base `--since` takes is the base itself;
- one run at a time, capped at 45 minutes by SIGINT (SwiftMutator writes partial results on it); a
  capped run is a lower bound. The driver waits up to 5 minutes for the 1-minute load average to
  fall below 4 before each run and records the load before and after.

SwiftMutator was built at `9d7c9fc` with
`swift build -c release --package-path <SwiftMutator> --scratch-path <scratch>/swiftmutator-build`
(binary SHA-256 `35fa7407…3517`, `--version` 0.1.0). `--scratch-path` keeps the build out of the
repository, but SwiftPM still rewrote its `Package.resolved` (it dropped a stale
`xctest-dynamic-overlay` pin); that was restored with `git checkout -- Package.resolved`. To leave
the repository untouched, build from an exported copy instead:
`git -C <SwiftMutator> archive HEAD | tar -x -C <scratch>/swiftmutator-src`, then
`swift build -c release --package-path <scratch>/swiftmutator-src`.

| Script | What it does |
|---|---|
| `run.sh SWIFT_MUTATOR REPOS OUT "package PR base head" [CAP]` | One PR: clone, run (every output line prefixed with its epoch time, `run.log`), `meta` (exit, wall, load, the copy's size), `uptime-before`/`-after`, the reports, and the log folder's `results.jsonl` and `summary.json` copied up; then removes the mutated copy and the clone |
| `run-all.sh SWIFT_MUTATOR REPOS OUT "spec" ...` | The driver: `run.sh` on each PR in turn, after the load wait (`MAXLOAD`, `WAIT`, `CAP` override 4, 300 s, 2700 s); `OUT/waits.txt` |
| `configs/*.yml` | The variants passed as `MUTER_CONFIG`: `swift-test.yml` (SwiftPM's test command, for swift-custom-dump, whose top folder holds `CustomDump.xcworkspace`, so SwiftMutator's own guess is xcodebuild), `argument-parser-skip.yml` (skips the 22 tests that fail at 961's head under plain `swift test`), and the same two with `stopAtFirstFailure: false` (`full-kill-list.yml`, `argument-parser-skip-full-kill-list.yml`), so every killing test is named, as TQ-7 needs |
| `summarize.py REPOS TIER2_DIRS RUNS_DIR ...` | The tables in `../results/mutation.md`: per run, the production diff, mutants discovered / not covered / dropped / tested, outcomes, wall time, and the ratios to head build+test and to Tier 2; the phases from `run.log` (copy, coverage run, discovery, baseline, mutants, report); medians and nearest-rank p90 |

```bash
R=<scratch>/realrepo                     # repos/ (clones), results-v3/ (revid reports with timing)
M=<scratch>/m0/mutation
SM=$M/swiftmutator-build/release/swift-mutator
Probes/CostStudy/mutation/run-all.sh $SM $R/repos $M/runs \
  "swift-log 522 109c380c2371099eea84742cf9e6b73f3436105e 4038b6a4f74a1426f47eb1dd5b4bb5628a15d597" ...
Probes/CostStudy/mutation/run-all.sh $SM $R/repos $M/runs2 ...                 # round 2, reverse order
C=Probes/CostStudy/mutation/configs
MUTER_CONFIG=$C/argument-parser-skip.yml Probes/CostStudy/mutation/run-all.sh $SM $R/repos $M/runs-cfg \
  "swift-argument-parser 961 93c68882a28d9c82cd87be0acb7d76e35494b9b5 f29e03f4f96125cd930a045b4c17145c7bd5557a"
MUTER_CONFIG=$C/swift-test.yml Probes/CostStudy/mutation/run-all.sh $SM $R/repos $M/runs-cfg \
  "swift-custom-dump 170 924df7d28207eb4f3528e0ef403d24ef3657671c 90ca35c98c2141bd52ef4aa3ccc329237108f50d"
# ... the same into $M/runs-cfg2; full-kill-list.yml (argument-parser-skip-full-kill-list.yml for 961)
# into $M/runs-full for the six PRs with mutants
python3 -I Probes/CostStudy/mutation/summarize.py $R/repos \
  <scratch>/m0/coverage/tier2,$R/results-v3 $M/runs $M/runs2 $M/runs-cfg $M/runs-cfg2 $M/runs-full
```

A folder's name sets the variant: one containing `cfg` is the config variant, `full` the
full-kill-list variant, anything else the defaults; its digits are the round.

The Tier 2 figures are fresh `revid pr --format json` runs with E94's timing block: the coverage
probe's `tier2.sh` runs of 2026-12-02 (`../coverage/`, six PRs) and the v3 reruns of the M0
real-repository run (four PRs). "Head build+test" is E94's: R11's resolution, first build and own
test run, in a fresh build directory with SwiftPM's caches warm.
