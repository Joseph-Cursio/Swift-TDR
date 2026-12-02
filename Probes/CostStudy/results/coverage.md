# Coverage cost (M0, issue #16: SM-8, SW-22, SW-23, WL-2, VA-2, NFR-15)

Probe: `Probes/CostStudy/coverage/` (README there). Nine merged PRs of the M0 real-repository run
(`docs/m0-real-repo-run.md`), one machine, one toolchain: **not** the M0 corpus, and no figure here is
a corpus figure for NFR-15 or VA-2.

| Item | Value |
|---|---|
| Machine | Apple M1, 8 cores, 16 GB, macOS 27.3 (26C5047e), shared with other jobs |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1), swift-driver 1.168.6; `xcrun llvm-cov` / `llvm-profdata` from the same Xcode (Apple LLVM 21.0.0) |
| revid | release build of HEAD `30354c6` for the six fresh Tier 2 runs; the three v3 reports (522, 367, 451) come from the v3 build of 2026-12-01 |
| Date | 2026-12-02, 08:43–09:47 local (v3 reports: 2026-12-01, 19:55–20:29, lid closed, no sleep inside those three runs per the v3 sleep notes) |
| Rounds | (a), (b), (c) twice per PR; round 1 runs plain first on odd-numbered PRs and instrumented first on even ones, round 2 the reverse. (d)'s fresh Tier 2 runs once per PR |
| Load | The 1-minute load average was sampled before and after every timed step (round 1 median 4.1, round 2 median 8.3, max 34.1). The steps ran one at a time, but the samples include the probe's own parallel compile jobs: builds raised the load on average (mean +1.3 for arm builds, +2.9 for the hybrids' production builds; case-paths' cold builds by 4.7–16.8, its hybrid builds lowered it), test steps by little (at most +2.3) and merge steps never. Background load at the probe's idle points was about 1.7–2.6. The samples cannot separate outside contention from the probe's own work |

Figures: seconds of wall time; "median / p90 (n=…)" with p90 the nearest rank; a ratio is
instrumented ÷ plain unless said otherwise. With n ≤ 9 the nearest-rank p90 is the maximum, i.e.
one PR's figure. A hybrid selection run exits 1 when its new tests fail on old code (N1).
argument-parser 961's head fails `ArgumentParserGenerateManualTests` and
`ArgumentParserGenerateDoccReferenceTests` in both variants: they invoke the `generate-manual` and
doc-generation executables, which `swift build --build-tests` does not build. Both are listed at
the end and are not probe failures.

## What it shows

- **Instrumenting the pure arms in place costs about nothing at these sizes.** A cold `swift build
  --build-tests --build-system swiftbuild` with `--enable-code-coverage` took 1.01× the plain build
  (p90 1.03, n=18 observations of 9 PRs, builds 8–45 s), the instrumented test runs 1.02× (p90 1.10),
  and merge + export of the whole package 0.08 s (p90 0.97 s; 0.7 + 0.2 s for case-paths, 123
  profiles). An instrumented pure arm, build + test + merge + export, cost 1.02× a plain one (p90
  1.05). The plain bundles carry no coverage sections (`otool -l`: no `__llvm_covmap`); the
  instrumented ones do, and the exports list every production file with line counts.
- **SwiftPM's own coverage path cannot be compared from this run.** `swift test
  --enable-code-coverage` always ran second, in the same workspace, after the `LLVM_PROFILE_FILE`
  run of the same tests, and was faster than it in 16 of 18 observations (down to 0.77×), although
  it also merges and exports. That points to a first-`swift test` warm-up, not a saving; the order was
  never alternated, and nothing checked that SwiftPM wrote its coverage JSON before `.build` was
  deleted.
- **Two designs, two prices (SW-22).** SW-22 asks for a *separate* instrumented build. Priced that
  way (one more cold instrumented build + test per side), coverage moves the SM-8 median from 4.40×
  to 6.52× (6.42× without 250), past VA-2's 5× line. Instrumenting the pure arms themselves gives
  4.66×; that needs SW-22 changed and is a recommendation, not a measurement of the PRD's design.
- **Instrumented hybrids (WL-2) cost what plain ones cost, under in-place instrumentation.** The
  hybrid here is built incrementally on an already instrumented production build, which exists only
  if the pure arms are instrumented in place. Its incremental build took 0.99× the plain hybrid build
  (p90 1.02, n=12, 6 PRs × 2 rounds), hybrid build + selection run + merge + export 1.01× (p90 1.06).
  The added seconds per instrumented hybrid ranged from -0.20 to 1.87 (median 0.03): noise. Under
  separate builds an instrumented hybrid would also need its own instrumented cold build of the
  production revision; that was not priced. The plain hybrid build was 0.27× of its revision's cold
  build (p90 0.45), as the swap probe found (0.19–0.41).
- **SW-23's held-coverage mode is priced by `swift test`'s per-invocation overhead, not by
  coverage.** One held test through revid's single-test invocation cost 1.57 s run + merge + export
  (p90 3.78, n=108 runs of 54 distinct tests, 6 per package, each run in both rounds), of which merge
  + changed-file export was 0.04 s (p90 0.21). The same test run straight from its bundle (`xcrun
  xctest -XCTest`, or `swiftpm-testing-helper` for Swift Testing) took 0.14 s (p90 0.15, n=91 runs).
  The overhead was measured under revid's fresh-HOME policy: every invocation gets a new home, which
  points SwiftPM's per-user caches at an empty directory (each run's lock files name
  `<fresh home>/Library/Caches/org.swift.swiftpm/manifests/manifest.db`), and the per-test cost rises with the dependency graph (swift-log 1.21 s, service-lifecycle 2.18 s). A
  shared SwiftPM cache for the `swift test` driver (with the test process keeping its fresh home)
  was not timed, so direct bundle runs are one lever, not shown to be the only one. Per package the
  median run + M+E ranged from 1.21 s (swift-log) to 3.86 s (case-paths); case-paths' held steps
  ran at a mean load of 16.9 (between its own swift-syntax builds) against 3.7–8.5 for the others,
  so its figure is confounded by load and possibly by manifest recompiles across its graph (its
  direct run was 0.15 s).
- **SM-8.** Over the nine PRs, Tier 2 ÷ head build+test (E94's block) had median 4.40 (p90 = max
  21.59, n=9; 4.16 / 8.09 without service-lifecycle 250, whose R01 hit four 120 s watchdog
  TIMEOUTs). Coverage of the pure arms in place plus SW-23's default per-test coverage (flagged ∪
  new/modified rows, both sides) raised the median to 4.66 (p90 21.81; 4.66 / 9.41 without 250); a
  separate instrumented build per side (SW-22's wording) to 6.52 (p90 23.36; 6.42 / 11.19).
  Instrumented hybrids added nothing measurable (4.66). The held-coverage mode on R11 alone raised it
  to 17.80 (p90 31.17; 14.32 / 31.17), on both pure sides to 26.18 (p90 56.47); with direct bundle
  runs in place of `swift test`, held mode on R11 came to 5.73 (p90 22.32; 5.42 / 10.33). The n=9
  set mixes two revid builds and two machine states: 3 v3 reports (2026-12-01) and 6 fresh runs at
  `30354c6`.
- **SW-23's default per-test coverage** (flagged ∪ new/modified rows that ran, both sides, an upper
  bound) adds 0–1.31× head build+test, i.e. 0–0.66× per side, over 0–8 rows that ran. Rows NOT-RUN
  in both pure arms are left out: 15 of 15 for 367, 19 of 21 for 352, 91 of 94 for 451.
- **Held mode alone, one side,** is held count × 1.2–3.9 s: 0.9–14 min for these PRs (44–541 held
  tests). That is 3.8–25.3× E94's head build + test (median 7.27, p90 = max 25.30, n=9), or
  4.1–26.8× the probe's own plain build + test, which excludes resolution (median 9.40). SW-23's
  estimate ("about 1 s or more per test", 40+ min per revision for 2,000 tests) holds for `swift
  test` (2,000 × 1.57 s ≈ 52 min); direct bundle runs would bring 2,000 tests to about 6 min (0.14 +
  0.04 s each).
- **NFR-15.** Not readable here: E94's head build+test has warm SwiftPM caches, not NFR-15's cold
  build, and NFR-15 covers PRs touching ≤ 20 tests. Counting new, modified, dropped and silenced
  rows as "touching", all nine PRs are in scope (plain median 4.40); counting support-affected rows
  too, six are (median 4.16, p90 = max 21.59; 961, 451 and 248 are out).

### (a) Pure arm, cold build + test, plain against instrumented (head tree)

Seconds. Tests = revid's channel runs (Swift Testing, then `--parallel` XCTest, as the package has them). Cov tests run the instrumented bundles with `LLVM_PROFILE_FILE` (SW-22); merge = `llvm-profdata merge -sparse`, export = `llvm-cov export` JSON of every production file. SwiftPM cov = the same channel runs with `swift test --enable-code-coverage` (its own merge and JSON export inside). Ratios are instrumented ÷ plain.

| PR | Round | Plain build | Plain tests | Plain B+T | Cov build | Cov tests | Merge | Export | Cov B+T+M+E | Build × | Tests × | Total × | SwiftPM cov tests | Profiles | Export MB |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-argument-parser-961 | 1 | 24.7 | 6.5 | 31.2 | 24.9 | 6.3 | 0.04 | 0.06 | 31.4 | 1.01 | 0.97 | 1.00 | 4.9 | 67 | 1.8 |
| swift-argument-parser-961 | 2 | 27.0 | 6.1 | 33.1 | 26.3 | 6.5 | 0.05 | 0.06 | 32.9 | 0.97 | 1.06 | 0.99 | 5.1 | 67 | 1.8 |
| swift-async-algorithms-451 | 1 | 16.3 | 11.8 | 28.1 | 16.6 | 12.0 | 0.49 | 0.07 | 29.2 | 1.02 | 1.02 | 1.04 | 11.9 | 365 | 3.1 |
| swift-async-algorithms-451 | 2 | 17.1 | 12.3 | 29.3 | 17.6 | 12.6 | 0.52 | 0.07 | 30.8 | 1.03 | 1.03 | 1.05 | 12.7 | 365 | 3.1 |
| swift-case-paths-248 | 1 | 42.6 | 7.8 | 50.4 | 44.1 | 8.8 | 0.74 | 0.23 | 53.9 | 1.03 | 1.12 | 1.07 | 8.4 | 123 | 11.8 |
| swift-case-paths-248 | 2 | 45.2 | 8.0 | 53.1 | 45.1 | 8.7 | 0.76 | 0.24 | 54.9 | 1.00 | 1.10 | 1.03 | 7.9 | 123 | 11.8 |
| swift-custom-dump-170 | 1 | 11.7 | 5.1 | 16.8 | 11.6 | 5.2 | 0.05 | 0.03 | 16.8 | 0.99 | 1.01 | 1.00 | 4.8 | 108 | 0.6 |
| swift-custom-dump-170 | 2 | 12.3 | 5.0 | 17.3 | 12.4 | 5.0 | 0.05 | 0.03 | 17.4 | 1.01 | 0.99 | 1.01 | 4.6 | 108 | 0.6 |
| swift-http-types-155 | 1 | 8.4 | 1.6 | 10.0 | 8.6 | 1.6 | 0.01 | 0.02 | 10.2 | 1.02 | 1.02 | 1.02 | 1.2 | 2 | 0.3 |
| swift-http-types-155 | 2 | 8.7 | 1.5 | 10.3 | 8.8 | 1.5 | 0.01 | 0.02 | 10.4 | 1.01 | 0.98 | 1.01 | 1.2 | 2 | 0.3 |
| swift-log-522 | 1 | 8.1 | 1.9 | 10.0 | 8.1 | 1.9 | 0.02 | 0.03 | 10.0 | 1.00 | 1.00 | 1.00 | 1.6 | 2 | 0.7 |
| swift-log-522 | 2 | 8.5 | 1.9 | 10.4 | 8.3 | 2.1 | 0.02 | 0.03 | 10.4 | 0.97 | 1.10 | 1.00 | 1.6 | 2 | 0.7 |
| swift-numerics-352 | 1 | 11.6 | 11.7 | 23.3 | 11.7 | 11.9 | 0.03 | 0.03 | 23.6 | 1.01 | 1.01 | 1.01 | 11.0 | 73 | 0.7 |
| swift-numerics-352 | 2 | 12.1 | 11.9 | 23.9 | 12.4 | 12.0 | 0.03 | 0.03 | 24.4 | 1.03 | 1.01 | 1.02 | 11.4 | 73 | 0.7 |
| swift-service-lifecycle-250 | 1 | 13.8 | 5.7 | 19.6 | 14.0 | 6.0 | 0.10 | 0.05 | 20.1 | 1.01 | 1.04 | 1.03 | 5.9 | 75 | 2.5 |
| swift-service-lifecycle-250 | 2 | 14.9 | 6.0 | 20.9 | 15.2 | 6.1 | 0.11 | 0.05 | 21.5 | 1.02 | 1.03 | 1.03 | 6.2 | 75 | 2.5 |
| swift-system-367 | 1 | 10.5 | 4.9 | 15.4 | 10.2 | 5.3 | 0.04 | 0.03 | 15.5 | 0.97 | 1.07 | 1.01 | 4.6 | 74 | 0.8 |
| swift-system-367 | 2 | 10.5 | 4.8 | 15.3 | 10.7 | 5.3 | 0.04 | 0.03 | 16.1 | 1.02 | 1.10 | 1.05 | 4.6 | 74 | 0.8 |

| Figure | Median / p90 over every observation | Median / p90 over PRs (mean of rounds) |
|---|---|---|
| Build × | 1.01 / 1.03 (n=18) | 1.01 / 1.03 (n=9) |
| Tests × | 1.02 / 1.10 (n=18) | 1.02 / 1.11 (n=9) |
| Total × (B+T+merge+export) | 1.02 / 1.05 (n=18) | 1.02 / 1.05 (n=9) |
| Total × with SwiftPM's coverage path | 0.98 / 1.04 (n=18) | 0.98 / 1.03 (n=9) |
| Merge + export (s) | 0.08 / 0.97 (n=18) | 0.08 / 0.98 (n=9) |
| Plain head B+T (s) | 20.23 / 50.44 (n=18) | 20.23 / 51.79 (n=9) |
| Instrumented B+T+M+E (s) | 20.83 / 53.85 (n=18) | 20.83 / 54.37 (n=9) |

### (b) Hybrid R01 (base production + head tests), plain against instrumented

Seconds. Pure build = the production revision's first build in a fresh workspace (cold); hybrid build = the incremental build after the overlay swap, test bundles deleted first (as revid); hybrid tests = the R01 selection from the PR report, revid's filters.

| PR | Round | Selection (ST/XC) | Plain pure build | Plain hybrid build | Plain hybrid tests | Cov pure build | Cov hybrid build | Cov hybrid tests | Merge+export | Hybrid build × | Hybrid B+T × (incl. M+E) | Pure build × |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-argument-parser-961 | 1 | 270/1 | 24.2 | 11.8 | 6.1 | 25.3 | 11.7 | 6.0 | 0.09 | 0.99 | 0.99 | 1.04 |
| swift-argument-parser-961 | 2 | 270/1 | 27.0 | 12.2 | 5.8 | 26.4 | 12.5 | 5.9 | 0.09 | 1.02 | 1.02 | 0.97 |
| swift-async-algorithms-451 | 1 | 0/361 | 16.3 | 4.2 | 10.6 | 16.4 | 4.1 | 10.1 | 0.54 | 0.99 | 1.00 | 1.01 |
| swift-async-algorithms-451 | 2 | 0/361 | 17.1 | 4.3 | 10.4 | 18.6 | 4.5 | 11.5 | 0.61 | 1.05 | 1.13 | 1.09 |
| swift-case-paths-248 | 1 | 5/21 | 44.4 | 6.3 | 9.1 | 45.0 | 5.8 | 9.9 | 0.46 | 0.93 | 1.06 | 1.01 |
| swift-case-paths-248 | 2 | 5/21 | 44.7 | 5.3 | 8.9 | 44.9 | 5.4 | 9.3 | 0.45 | 1.02 | 1.06 | 1.00 |
| swift-custom-dump-170 | 1 | 0/6 | 11.7 | 2.6 | 2.2 | 11.8 | 2.6 | 2.2 | 0.04 | 0.99 | 1.01 | 1.01 |
| swift-custom-dump-170 | 2 | 0/6 | 12.2 | 2.7 | 2.1 | 12.3 | 2.6 | 2.2 | 0.04 | 0.99 | 1.02 | 1.00 |
| swift-log-522 | 1 | 2/0 | 8.3 | 3.7 | 1.5 | 8.1 | 3.5 | 1.5 | 0.04 | 0.95 | 0.98 | 0.98 |
| swift-log-522 | 2 | 2/0 | 8.3 | 3.7 | 1.6 | 8.4 | 3.5 | 1.5 | 0.04 | 0.95 | 0.96 | 1.01 |
| swift-numerics-352 | 1 | 0/13 | 11.5 | 3.2 | 2.1 | 11.8 | 3.1 | 2.2 | 0.04 | 0.95 | 0.99 | 1.02 |
| swift-numerics-352 | 2 | 0/13 | 12.0 | 3.5 | 2.2 | 12.0 | 3.4 | 2.1 | 0.05 | 0.98 | 0.97 | 1.00 |

| Figure | Median / p90 |
|---|---|
| Hybrid build × | 0.99 / 1.02 (n=12) |
| Hybrid build + selection tests × (incl. merge+export) | 1.01 / 1.06 (n=12) |
| Pure (production) cold build × | 1.01 / 1.04 (n=12) |
| Seconds added per instrumented hybrid | 0.03 / 0.91 (n=12) |
| Plain hybrid build ÷ plain pure build | 0.27 / 0.45 (n=12) |

Seconds added per instrumented hybrid range from -0.20 to 1.87: within run-to-run noise (several are negative). The SM-8 model in (d) counts a negative delta as 0.

### (c) SW-23 held-coverage mode: one instrumented run per held test (build reused)

Seconds per held test. Run = revid's single-test `swift test --skip-build --filter` (XCTest with `--parallel`) on the instrumented build with `LLVM_PROFILE_FILE`; M+E = merge + lcov export of the PR's changed production files; SwiftPM = the same run with `--enable-code-coverage`; direct = the bundle run without `swift test` (`xcrun xctest -XCTest` for XCTest, from round 1; `swiftpm-testing-helper` for Swift Testing, round 2 only). Extrapolation = held count × median per-test (run+M+E), one side.

| PR | Tests (ST/XC) | Run | M+E | Run+M+E | SwiftPM path | Direct bundle run | Held (report) | Held mode, one side (s) | ÷ probe's plain B+T (no resolution) | ÷ E94 head B+T |
|---|---|---|---|---|---|---|---|---|---|---|
| swift-log-522 | 12/0 | 1.17 / 1.19 (n=12) | 0.04 / 0.04 (n=12) | 1.21 / 1.23 (n=12) | 1.20 / 1.28 (n=12) | 0.07 / 0.07 (n=6) | 172 | 208 | 20.41 | 16.53 |
| swift-http-types-155 | 12/0 | 1.19 / 1.21 (n=12) | 0.03 / 0.03 (n=12) | 1.22 / 1.24 (n=12) | 1.21 / 1.23 (n=12) | 0.07 / 0.08 (n=6) | 44 | 54 | 5.31 | 4.43 |
| swift-system-367 | 0/12 | 1.31 / 1.32 (n=12) | 0.04 / 0.04 (n=12) | 1.34 / 1.36 (n=12) | 1.35 / 1.39 (n=12) | 0.14 / 0.15 (n=12) | 78 | 105 | 6.82 | 5.77 |
| swift-numerics-352 | 0/12 | 1.38 / 1.92 (n=12) | 0.04 / 0.04 (n=12) | 1.42 / 1.95 (n=12) | 1.41 / 1.98 (n=12) | 0.14 / 0.71 (n=12) | 68 | 96 | 4.08 | 3.80 |
| swift-custom-dump-170 | 0/12 | 1.54 / 1.61 (n=12) | 0.04 / 0.04 (n=12) | 1.58 / 1.64 (n=12) | 1.57 / 1.61 (n=12) | 0.14 / 0.14 (n=12) | 102 | 161 | 9.44 | 8.38 |
| swift-service-lifecycle-250 | 0/12 | 2.13 / 2.21 (n=12) | 0.05 / 0.06 (n=12) | 2.18 / 2.27 (n=12) | 2.18 / 2.22 (n=12) | 0.13 / 0.15 (n=12) | 72 | 157 | 7.77 | 6.02 |
| swift-argument-parser-961 | 10/2 | 1.53 / 1.73 (n=12) | 0.07 / 0.07 (n=12) | 1.59 / 1.79 (n=12) | 1.65 / 1.85 (n=12) | 0.09 / 0.14 (n=7) | 541 | 862 | 26.82 | 25.30 |
| swift-async-algorithms-451 | 0/12 | 1.78 / 1.80 (n=12) | 0.06 / 0.07 (n=12) | 1.84 / 1.87 (n=12) | 1.87 / 1.95 (n=12) | 0.14 / 0.14 (n=12) | 358 | 660 | 22.97 | 19.82 |
| swift-case-paths-248 | 0/12 | 3.65 / 4.25 (n=12) | 0.22 / 0.22 (n=12) | 3.86 / 4.47 (n=12) | 4.32 / 4.82 (n=12) | 0.15 / 0.19 (n=12) | 126 | 487 | 9.40 | 7.27 |

The six tests per package are the same in both rounds, so n counts runs: 108 runs of 54 distinct tests (91 direct runs).

| Figure (every sampled run) | Median / p90 |
|---|---|
| Instrumented single-test run (s) | 1.53 / 3.57 (n=108) |
| Merge + changed-file export (s) | 0.04 / 0.21 (n=108) |
| Per held test, run + M+E (s) | 1.57 / 3.78 (n=108) |
| Per held test, SwiftPM path (s) | 1.57 / 4.01 (n=108) |
| Per held test, direct bundle run (s) | 0.14 / 0.15 (n=91) |
| Held mode (one side) ÷ the probe's plain B+T, over PRs | 9.40 / 26.82 (n=9) |
| Held mode (one side) ÷ E94's head B+T, over PRs | 7.27 / 25.30 (n=9) |

### (d) SM-8: Tier 2 ÷ head build+test, without and with coverage

Tier 2 and head B+T from E94's timing block (the v3 report, or a fresh tier2.sh run where the saved report predates E94). Coverage terms from (a)–(c) for the same PR, measured on the head tree and applied to both pure sides. In place: the pure arms themselves are built and run instrumented (adds the build and test deltas plus merge+export, per side). Separate (SW-22's wording): an extra cold instrumented build + instrumented test runs + merge+export per side. Per-test: flagged ∪ new/modified rows (SW-23's default) that ran in a pure arm (rows NOT-RUN in both pure arms left out) × the PR's median per-test cost, on both sides (upper bound; an N row reads R11 only). Hybrids: + the instrumented hybrid's extra seconds (b) per hybrid that ran, PR's own figure where measured, else the (b) median. Held: + held count × the PR's median per-test cost (run + merge + export) on R11 alone (added and changed lines), on both sides (deleted lines read base-side coverage, WL-5), and on R11 with the direct bundle run's median in place of `swift test` (plus the same merge + export).

| PR | Report | Tier 2 (s) | Head B+T (s) | Plain × | Per-test rows (not-run) | Per-test term ÷ head B+T | + in place × | + separate × | + instrumented hybrids × (hybrids run) | Held | + held mode, R11 × | + held mode, both sides × | + held mode, R11, direct runs × |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-log-522 | results-v3/swift-log-522.json | 49.5 | 12.6 | 3.93 | 2 (0) | 0.38 | 4.31 | 5.93 | 4.31 (1) | 172 | 20.84 | 37.37 | 5.73 |
| swift-http-types-155 | fresh (tier2.sh) | 41.6 | 12.1 | 3.42 | 6 (0) | 1.21 | 4.66 | 6.32 | 4.66 (1) | 44 | 9.09 | 13.51 | 5.01 |
| swift-system-367 | results-v3/swift-system-367.json | 40.2 | 18.2 | 2.21 | 15 (15) | 0.00 | 2.26 | 3.95 | 2.26 (0) | 78 | 8.03 | 13.81 | 3.02 |
| swift-numerics-352 | fresh (tier2.sh) | 111.6 | 25.4 | 4.40 | 21 (19) | 0.22 | 4.66 | 6.52 | 4.66 (2) | 68 | 8.46 | 12.26 | 5.12 |
| swift-custom-dump-170 | fresh (tier2.sh) | 155.4 | 19.2 | 8.09 | 9 (1) | 1.31 | 9.41 | 11.19 | 9.42 (2) | 102 | 17.80 | 26.18 | 10.33 |
| swift-service-lifecycle-250 | fresh (tier2.sh) | 563.9 | 26.1 | 21.59 | 1 (0) | 0.17 | 21.81 | 23.36 | 21.81 (1) | 72 | 27.82 | 33.84 | 22.32 |
| swift-argument-parser-961 | fresh (tier2.sh) | 174.5 | 34.1 | 5.12 | 8 (0) | 0.75 | 5.87 | 7.75 | 5.87 (2) | 541 | 31.17 | 56.47 | 8.39 |
| swift-async-algorithms-451 | results-v3/swift-async-algorithms-451.json | 162.7 | 33.3 | 4.89 | 94 (91) | 0.33 | 5.29 | 7.02 | 5.35 (2) | 358 | 25.17 | 44.99 | 7.48 |
| swift-case-paths-248 | fresh (tier2.sh) | 224.7 | 66.9 | 3.36 | 2 (1) | 0.12 | 3.55 | 5.10 | 3.58 (2) | 126 | 10.85 | 18.12 | 4.26 |

| Multiplier | Median / p90, every PR | Median / p90, PRs with no TIMEOUT cell |
|---|---|---|
| Tier 2, no coverage | 4.40 / 21.59 (n=9) | 4.16 / 8.09 (n=8) |
| + pure-arm coverage, in place, + per-test | 4.66 / 21.81 (n=9) | 4.66 / 9.41 (n=8) |
| + pure-arm coverage, separate build, + per-test | 6.52 / 23.36 (n=9) | 6.42 / 11.19 (n=8) |
| + instrumented hybrids | 4.66 / 21.81 (n=9) | 4.66 / 9.42 (n=8) |
| + held-coverage mode, R11 only | 17.80 / 31.17 (n=9) | 14.32 / 31.17 (n=8) |
| + held-coverage mode, both pure sides | 26.18 / 56.47 (n=9) | 22.15 / 56.47 (n=8) |
| + held-coverage mode, R11 only, direct bundle runs | 5.73 / 22.32 (n=9) | 5.42 / 10.33 (n=8) |

With n ≤ 9 the nearest-rank p90 is the maximum: over every PR it is one PR's single Tier 2 run (service-lifecycle 250 for the plain multiplier). The per-test term alone (both sides, an upper bound) ranges from 0.00 to 1.31× head B+T.

Load average (1 min) across every timed step: median 6.30, max 34.09, min 2.16.

Non-zero exits: swift-argument-parser-961-r1/R01/cov hybrid-test-st exit 1; swift-argument-parser-961-r1/R01/plain hybrid-test-st exit 1; swift-argument-parser-961-r1/cov spm-test-st exit 1; swift-argument-parser-961-r1/cov test-st exit 1; swift-argument-parser-961-r1/plain test-st exit 1; swift-argument-parser-961-r2/R01/cov hybrid-test-st exit 1; swift-argument-parser-961-r2/R01/plain hybrid-test-st exit 1; swift-argument-parser-961-r2/cov spm-test-st exit 1; swift-argument-parser-961-r2/cov test-st exit 1; swift-argument-parser-961-r2/plain test-st exit 1; swift-async-algorithms-451-r1/R01/cov hybrid-test-xc exit 1; swift-async-algorithms-451-r1/R01/plain hybrid-test-xc exit 1; swift-async-algorithms-451-r2/R01/cov hybrid-test-xc exit 1; swift-async-algorithms-451-r2/R01/plain hybrid-test-xc exit 1; swift-case-paths-248-r1/R01/cov hybrid-test-st exit 1; swift-case-paths-248-r1/R01/plain hybrid-test-st exit 1; swift-case-paths-248-r2/R01/cov hybrid-test-st exit 1; swift-case-paths-248-r2/R01/plain hybrid-test-st exit 1; swift-custom-dump-170-r1/R01/cov hybrid-test-xc exit 1; swift-custom-dump-170-r1/R01/plain hybrid-test-xc exit 1; swift-custom-dump-170-r2/R01/cov hybrid-test-xc exit 1; swift-custom-dump-170-r2/R01/plain hybrid-test-xc exit 1; swift-log-522-r1/R01/cov hybrid-test-st exit 1; swift-log-522-r1/R01/plain hybrid-test-st exit 1; swift-log-522-r2/R01/cov hybrid-test-st exit 1; swift-log-522-r2/R01/plain hybrid-test-st exit 1; swift-numerics-352-r1/R01/cov hybrid-test-xc exit 1; swift-numerics-352-r1/R01/plain hybrid-test-xc exit 1; swift-numerics-352-r2/R01/cov hybrid-test-xc exit 1; swift-numerics-352-r2/R01/plain hybrid-test-xc exit 1

