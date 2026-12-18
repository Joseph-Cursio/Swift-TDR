# Coverage cost probe (M0, issue #16)

Prices coverage for SM-8 and VA-2: SW-22/SW-23's instrumented pure arms, WL-2's instrumented
hybrid builds, and SW-23's held-coverage mode (one instrumented run per held test), against the
plain build + test revid runs today. Results: `../results/coverage.md`. The scripts never touch the
clones' working trees: every tree is exported with `git archive` into the work directory.

Every build and test invocation copies revid's (Swift 6.4):

- build: `swift build --build-tests --build-system swiftbuild --no-color-diagnostics`
  (`SwiftWorkspace.build`), instrumented with `--enable-code-coverage` added;
- tests: `swift test --skip-build --build-system swiftbuild`, then `--disable-xctest
  --event-stream-output-path F --event-stream-version 6.4` for Swift Testing and `--parallel
  --disable-swift-testing --xunit-output F` for XCTest (`SwiftArmRunner`), each with revid's test
  environment (`SwiftDeterminismControls.testEnvironment`: PATH and the toolchain variables only, a
  fresh HOME / CFFIXED_USER_HOME / TMPDIR, `SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=en_US_POSIX`,
  revid's pin when the study ran; since E105 revid pins `LC_ALL=C`, which macOS's C library reads the same);
- coverage collection (SW-22): the instrumented bundles run with `LLVM_PROFILE_FILE=<dir>/%p.profraw`,
  then `xcrun llvm-profdata merge -sparse` and `xcrun llvm-cov export` (the Xcode toolchain's, which
  matches the compiler). SwiftPM's own path (`swift test --enable-code-coverage`, which merges and
  writes a whole-package JSON inside the step) is timed beside it.

| Script | What it times |
|---|---|
| `lib.sh` | Helpers: `timed` (one TSV line per step with the 1-minute load average before and after), the export, revid's test environment, the flag sets |
| `arm.sh` | (a) one cold pure arm, `plain` or `cov`: resolve (not counted), build, the channel runs; `cov` adds merge, export (JSON with per-file segments for every production file) and SwiftPM's coverage path |
| `hybrid.sh` | (b) one hybrid (R01), `plain` or `cov`: the production revision's first build, the overlay (each root the report's `overlay.swapped` lists, rewritten from the tests' revision), bundles deleted, the incremental hybrid build, and the R01 selection from the report with revid's filters (`selection_filters.py`) |
| `held.sh` | (c) on `arm.sh`'s instrumented workspace (build reused), K tests evenly spaced from `swift test list`: revid's single-test run with `LLVM_PROFILE_FILE`, merge, an lcov export restricted to the PR's changed production files; SwiftPM's coverage path; and the bundle run directly, without `swift test` (`xcrun xctest -XCTest Module.Class/test` for XCTest; `swiftpm-testing-helper --test-bundle-path … --testing-library swift-testing` for Swift Testing, added before round 2, so round 1 has no Swift Testing direct runs) |
| `run-all.sh` | The driver: nine PRs (`ONLY="package ..."` limits it), one step at a time; round 1 runs plain first on odd PRs and instrumented first on even ones, round 2 the reverse |
| `tier2.sh` | (d) a fresh `revid pr --format json` for a PR whose saved report predates E94's timing block |
| `summarize.py` | The tables in `../results/coverage.md`, (a)–(d), medians and nearest-rank p90 |

```bash
R=<scratch>/realrepo                       # repos/ (clones), results*/ (revid PR reports)
O=<scratch>/m0/coverage/round1
T=<scratch>/m0/coverage/tier2
Probes/CostStudy/coverage/run-all.sh $R/repos $R $O 1 all
Probes/CostStudy/coverage/run-all.sh $R/repos $R ${O%1}2 2 all      # second round, the other order
Probes/CostStudy/coverage/tier2.sh .build/release/revid $R/repos $T \
  "swift-numerics 352 <base> <head>" ...                              # PRs with no E94 timing yet
python3 -I Probes/CostStudy/coverage/summarize.py $R --tier2 $T $O/timings.tsv ${O%1}2/timings.tsv
```

The load samples include the probe's own builds (each build raises the 1-minute average), so they
do not measure outside contention. `swift test --enable-code-coverage` always runs after the
`LLVM_PROFILE_FILE` run of the same tests in `arm.sh`, so their difference is confounded with order.
Held-mode runs give every `swift test` a fresh home, as revid does, which also empties SwiftPM's
manifest cache.

The hybrid reports are the latest revid run of each PR that built a hybrid with a selection
(`results-v3` for swift-log 522 and async-algorithms 451, the v2 reruns for numerics 352,
custom-dump 170, argument-parser 961 and case-paths 248). A hybrid's selection run exits 1 when its new tests fail
on old code, as they should (N1); that is not a probe failure.

## On corpus PRs, in the VM

M0 asks for coverage cost on at least 10 SwiftPM repositories. The nine PRs above come from the real-repository run;
the corpus half adds tuning-1 PRs, one per repository, chosen by a fixed rule. Building them runs third-party code,
so it runs only in the Tart VM revid-corpus, never on the host.

| File | What it does |
|---|---|
| `corpus-select.py` | The sample: tuning-1 PRs whose landed sides both build (build.json `builds`), with a test target and at least one row, ranked by SHA-256 of `<seed>\|coverage\|<database id>\|<number>`, the first of each repository, 12 repositories. Output committed as `corpus-tuning-1.tsv` |
| `guest.sh` | The run, per PR: an untimed resolve of the head tree to fill SwiftPM's caches, then two rounds of revid's Tier 2 run (the SM-8 numerator and E94's head build+test), `arm.sh` plain and instrumented (order alternating as `run-all.sh`), `held.sh` with 6 tests, and `hybrid.sh` on R01 when its selection is not empty. The arms reuse the Tier 2 run's pins (EX-10's cutoff) |

On this run every step has a watchdog (`lib.sh`'s `STEP_CAP`, 3,600 s in all) and every test step (`held-spm` and
`held-direct` included) is stopped after `QUIET`, 120 s, in which neither its log nor any file under a
`swiftpm-test-output` directory (Swift Testing's live event streams, E110) changed: revid's activity signal less its
process churn. Every step also has revid's current test environment (`TEST_LC_ALL=C`, E105; `KEYCHAIN=1`, a fresh
home with its own empty default keychain, E109, in the VM only). The nine-PR run had neither. `held.sh` sorts the
test list before picking, so both rounds pick the same tests; the first corpus run did not, and HTMLKit #222's rounds
picked different ones.

The first corpus run's watchdog matched only files whose own name held `swiftpm-test-output`, so it never saw the
event streams inside that directory and stopped every Swift Testing step 120 s after it started. Only
homomorphic-encryption #196 had a Swift Testing step that long; it was run again with the fix.

```bash
# <stage>/in: guest.sh, lib.sh, arm.sh, held.sh, hybrid.sh, selection_filters.py, sample.tsv (corpus-tuning-1.tsv),
# revid.bundle (`git bundle create <stage>/in/revid.bundle HEAD`); <stage>/out empty. The guest holds the clones.
python3 -I Probes/CostStudy/coverage/corpus-select.py tuning-1 > Probes/CostStudy/coverage/corpus-tuning-1.tsv
Probes/EnvProbe/Keychain/vm.sh <stage> guest.sh <revid commit> sample.tsv
python3 -I Probes/CostStudy/coverage/summarize.py --corpus <stage>/out Probes/CostStudy/coverage/corpus-tuning-1.tsv \
    > Probes/CostStudy/results/coverage-corpus.md
```

`summarize.py --corpus` reads the guest's report summaries (`reports/<label>-r<round>.json`, never the reports) and
takes each PR's Tier 2 and head build+test as the mean of its two rounds.
