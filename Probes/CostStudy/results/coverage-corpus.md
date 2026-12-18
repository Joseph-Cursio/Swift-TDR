# Coverage cost on corpus PRs (M0: SM-8, SW-22, SW-23, WL-2, VA-2 on ≥ 10 repositories)

Probe: `Probes/CostStudy/coverage/` (README there, "On corpus PRs, in the VM"). The twelve PRs of
`Probes/CostStudy/coverage/corpus-tuning-1.tsv`: tuning-1 PRs whose landed sides both build, with a test target and at
least one row, ranked by `corpus-select.py`'s fixed hash, one per repository. None of the twelve repositories is among
#16's nine (`coverage.md`), so the two studies cover 21 repositories between them.

| Item | Value |
|---|---|
| Machine | Tart VM revid-corpus (6 CPUs, 10 GB) on an Apple M1 host, guest macOS 27.0 (26A428); third-party code, so the VM only |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1), swift-driver 1.168.6 |
| revid | release build of `85b9932` in the guest (binary sha256 `8a8b2c71…`), `revid pr --tier 2` with corpus build's cutoff and `docs/corpus/revid.yml` |
| Date | 2026-12-18: eleven PRs 02:13–05:56 UTC; homomorphic-encryption #196 again 06:08–08:23 UTC with the fixed watchdog (below). Both rounds of each PR back to back |
| Rounds | two per PR: a Tier 2 run, then the head tree's pure arm plain and instrumented (order alternating as in `run-all.sh`), 6 held tests, and R01's hybrid plain and instrumented where the report's R01 ran a selection |
| Environment | every step under `lib.sh`'s watchdog (3,600 s in all; test and held runs also stopped after 120 s with no change to their output or to a Swift Testing stream file) and revid's test environment (LC_ALL=C, E105; a fresh home with its own empty default keychain, E109). #16's run had neither |

The first run's watchdog read only a step's output file, not Swift Testing's live stream files (E110), and the held
runs through SwiftPM's coverage path had no quiet limit. Only homomorphic-encryption #196 had a test step long enough
to meet either: its Swift Testing runs were stopped at about 123 s, while revid's own ran about 205 s. It was run again,
both rounds, with the fixed `lib.sh` and with `held.sh` sorting `swift test list`'s output before it picks (the hashes
of the scripts in this directory are the rerun's). No other PR had a test or held step stopped or longer than 100 s. On
the first run's `held.sh` the picks follow `swift test list`'s order, which varied between rounds in HTMLKit #222 only:
its two rounds sampled different tests, each a valid sample.

## What it shows

- **Instrumenting a pure arm costs about 2 %** (build 1.00×, tests 1.01×, with merge and export 1.02×; p90 1.05×,
  n = 12 PRs), as #16 found (1.02×). Merge and export take a median 0.05 s; the most is HTMLKit's 3.1 s (360 profiles,
  a 51 MB export).
- **SW-22's separate build is the price, not coverage.** In head build+test units, pure-arm coverage in place adds a
  median 0.03× (−0.03 to 0.11); a separate cold instrumented build per side adds 1.62× (1.51 to 1.95). SM-8 goes
  2.65× → 2.64× in place and 4.24× separate (medians; p90 3.24 → 3.35 and 5.15).
- **SW-23's default per-test runs** add nothing on 7 of the 12 PRs, which have no flagged, new or modified row that
  ran. ChaosTesting #1 has 21 such rows (17 new, 2 modified, 2 support-affected): 2.84× its 16.3 s head build+test,
  counted on both sides. A new row reads R11 only, so (17 + 2 × 4) × 1.10 s ÷ 16.3 s ≈ 1.69× is the tighter figure
  there. FloconSwift #7 adds 0.62×, the other three 0.11× or less. Per-test runs lift the p90 from 3.35× to 4.96×:
  FloconSwift's term alone would take it to 3.60×, ChaosTesting's to 4.96×.
- **The median falls in a gap.** Six PRs with no hybrid run read 2.11–2.31× and the five with hybrid runs 2.99–3.24×;
  homomorphic-encryption #196, with none, reads 11.41×. With n = 12 the median is the mean of 2.31 and 2.99, so one PR
  moves it (2.31× without #196). This is NFR-15's finding again: hybrids carry a PR past 3×. It is also why in place
  + per-test reads 3.12× against 2.64×: ChaosTesting crosses from the lower group to the upper. The median PR pays
  0.08× more; left without ChaosTesting's per-test term, the median would read about 2.7×.
- **Instrumented hybrids (WL-2) cost what plain ones cost**: hybrid build 1.00×, hybrid build + selection + merge and
  export 1.03× (n = 8, 4 PRs × 2), a median 0.20 s added per hybrid (−0.28 to 2.64 s, the most HTMLKit's merge and
  export). As in #16, measured on an instrumented production build, which exists only in the in-place design.
- **Held mode** (SW-23, opt-in): 1.51 s per held test per side through `swift test` (p90 4.95), 0.16 s straight from
  the bundle (p90 0.32), n = 142 runs. Its one-side cost is a median 3.27× the head build+test (p90 13.53), led by
  SQLite.swift #1319's 467 held tests (26.6×). SwiftPM's `--enable-code-coverage` path read close to the
  profile-file path except on the two largest packages: HTMLKit 13.9 s against 7.2 s, homomorphic-encryption 15.2 s
  against 4.5 s per test. It ran after the profile-file run each time, so a warm cache would favour it; its cause was
  not isolated.
- **homomorphic-encryption #196 is SW-20's case.** Its debug-built Swift Testing run stops making progress: revid's
  test step ends with TIMEOUT cells after 202–207 s, and each pure arm then spends 940–1,185 s in EX-9 reruns. The
  two rounds differ: the second also ran four EX-5 repeats per pure arm (about 500 s each arm) and flagged 2 rows, so
  Tier 2 took 2,439 s and 3,685 s (mean 3,060 s, 11.41×). The probe's channel runs end the same way, stopped after
  120 s with no change (exit 125) at about 198 s in every variant, so its (a) test seconds are the time to that stop,
  not a full run. The second column of (d) leaves it out.
- HTMLKit #222's XCTest runs exit 1 (failing tests at its head) in every variant; they are complete runs.
- Load: the 1-minute load average across timed steps had a median of 2.40 (max 9.60) on 6 CPUs.

### (a) Pure arm, cold build + test, plain against instrumented (head tree)

Seconds. Tests = revid's channel runs (Swift Testing, then `--parallel` XCTest, as the package has them). Cov tests run the instrumented bundles with `LLVM_PROFILE_FILE` (SW-22); merge = `llvm-profdata merge -sparse`, export = `llvm-cov export` JSON of every production file. SwiftPM cov = the same channel runs with `swift test --enable-code-coverage` (its own merge and JSON export inside). Ratios are instrumented ÷ plain.

| PR | Round | Plain build | Plain tests | Plain B+T | Cov build | Cov tests | Merge | Export | Cov B+T+M+E | Build × | Tests × | Total × | SwiftPM cov tests | Profiles | Export MB |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| CaptureContext_swift_generic_color-5 | 1 | 10.9 | 1.6 | 12.4 | 10.8 | 1.5 | 0.01 | 0.02 | 12.4 | 0.99 | 1.00 | 0.99 | 1.4 | 10 | 0.1 |
| CaptureContext_swift_generic_color-5 | 2 | 11.1 | 1.6 | 12.7 | 10.8 | 1.5 | 0.01 | 0.02 | 12.3 | 0.97 | 0.99 | 0.97 | 1.4 | 10 | 0.1 |
| GraphQLSwift_DataLoader-37 | 1 | 28.1 | 3.8 | 31.9 | 25.6 | 3.5 | 0.81 | 0.72 | 30.7 | 0.91 | 0.92 | 0.96 | 3.3 | 2 | 4.6 |
| GraphQLSwift_DataLoader-37 | 2 | 25.5 | 3.4 | 28.9 | 29.5 | 3.5 | 0.03 | 0.10 | 33.1 | 1.15 | 1.05 | 1.15 | 3.4 | 2 | 4.6 |
| KoichiroKAMADA_Yashima-7 | 1 | 12.9 | 3.1 | 16.1 | 12.6 | 3.1 | 0.01 | 0.02 | 15.8 | 0.97 | 0.99 | 0.98 | 2.9 | 1 | 0.2 |
| KoichiroKAMADA_Yashima-7 | 2 | 12.7 | 3.1 | 15.8 | 12.7 | 3.1 | 0.01 | 0.02 | 15.8 | 1.00 | 1.00 | 1.00 | 3.0 | 1 | 0.2 |
| apple_swift_homomorphic_encryption-196 | 1 | 58.8 | 197.9 | 256.6 | 60.1 | 199.7 | 0.71 | 1.56 | 262.0 | 1.02 | 1.01 | 1.02 | 195.9 | 1 | 22.1 |
| apple_swift_homomorphic_encryption-196 | 2 | 57.5 | 198.2 | 255.7 | 60.3 | 198.2 | 0.02 | 1.19 | 259.7 | 1.05 | 1.00 | 1.02 | 197.4 | 1 | 22.1 |
| brightdigit_SwiftTube-23 | 1 | 14.0 | 2.1 | 16.0 | 14.4 | 2.2 | 0.02 | 0.04 | 16.6 | 1.03 | 1.07 | 1.04 | 2.0 | 1 | 1.2 |
| brightdigit_SwiftTube-23 | 2 | 14.0 | 2.2 | 16.2 | 14.1 | 2.2 | 0.02 | 0.04 | 16.3 | 1.01 | 1.01 | 1.01 | 1.9 | 1 | 1.2 |
| drewmccormack_Forked-27 | 1 | 38.8 | 5.6 | 44.4 | 39.0 | 5.5 | 0.14 | 0.14 | 44.8 | 1.00 | 0.99 | 1.01 | 5.7 | 19 | 8.3 |
| drewmccormack_Forked-27 | 2 | 37.0 | 5.4 | 42.4 | 41.4 | 5.8 | 0.13 | 0.14 | 47.5 | 1.12 | 1.07 | 1.12 | 5.8 | 19 | 8.3 |
| elegantchaos_ChaosTesting-1 | 1 | 10.9 | 1.3 | 12.2 | 11.0 | 1.3 | 0.01 | 0.01 | 12.3 | 1.01 | 1.00 | 1.01 | 1.1 | 1 | 0.0 |
| elegantchaos_ChaosTesting-1 | 2 | 11.0 | 1.3 | 12.3 | 10.9 | 1.3 | 0.01 | 0.01 | 12.2 | 0.99 | 0.98 | 1.00 | 1.1 | 1 | 0.0 |
| ikhvorost_M3U8Decoder-5 | 1 | 11.3 | 5.0 | 16.3 | 11.5 | 5.1 | 0.02 | 0.02 | 16.6 | 1.02 | 1.01 | 1.02 | 4.8 | 24 | 0.1 |
| ikhvorost_M3U8Decoder-5 | 2 | 11.6 | 5.0 | 16.6 | 11.9 | 5.0 | 0.02 | 0.02 | 17.0 | 1.03 | 1.01 | 1.02 | 4.9 | 24 | 0.1 |
| openflocon_FloconSwift-7 | 1 | 12.9 | 1.4 | 14.3 | 13.1 | 1.4 | 0.02 | 0.02 | 14.5 | 1.01 | 1.03 | 1.01 | 1.2 | 1 | 0.4 |
| openflocon_FloconSwift-7 | 2 | 13.2 | 1.4 | 14.6 | 12.8 | 1.4 | 0.02 | 0.02 | 14.3 | 0.97 | 1.01 | 0.97 | 1.3 | 1 | 0.4 |
| sonmbol_KMPObservableBridge-11 | 1 | 11.8 | 2.2 | 14.0 | 12.1 | 2.2 | 0.02 | 0.02 | 14.3 | 1.03 | 0.97 | 1.02 | 2.1 | 33 | 0.2 |
| sonmbol_KMPObservableBridge-11 | 2 | 11.5 | 2.4 | 13.8 | 11.3 | 2.1 | 0.02 | 0.02 | 13.4 | 0.98 | 0.90 | 0.97 | 1.9 | 33 | 0.2 |
| stephencelis_SQLite.swift-1319 | 1 | 11.8 | 9.0 | 20.9 | 11.8 | 9.0 | 0.40 | 0.04 | 21.3 | 1.00 | 1.00 | 1.02 | 9.3 | 481 | 1.5 |
| stephencelis_SQLite.swift-1319 | 2 | 12.3 | 9.0 | 21.3 | 12.0 | 9.4 | 0.41 | 0.04 | 21.9 | 0.98 | 1.05 | 1.03 | 9.3 | 481 | 1.5 |
| vapor_community_HTMLKit-222 | 1 | 136.1 | 16.1 | 152.2 | 131.7 | 16.7 | 2.05 | 1.01 | 151.4 | 0.97 | 1.04 | 0.99 | 15.4 | 360 | 51.3 |
| vapor_community_HTMLKit-222 | 2 | 116.8 | 14.7 | 131.5 | 119.1 | 14.7 | 2.04 | 0.96 | 136.8 | 1.02 | 1.00 | 1.04 | 14.3 | 360 | 51.3 |

| Figure | Median / p90 over every observation | Median / p90 over PRs (mean of rounds) |
|---|---|---|
| Build × | 1.01 / 1.05 (n=24) | 1.00 / 1.04 (n=12) |
| Tests × | 1.00 / 1.05 (n=24) | 1.01 / 1.03 (n=12) |
| Total × (B+T+merge+export) | 1.01 / 1.04 (n=24) | 1.02 / 1.05 (n=12) |
| Total × with SwiftPM's coverage path | 1.00 / 1.02 (n=24) | 1.00 / 1.02 (n=12) |
| Merge + export (s) | 0.05 / 2.26 (n=24) | 0.05 / 1.74 (n=12) |
| Plain head B+T (s) | 16.25 / 152.17 (n=24) | 16.28 / 141.84 (n=12) |
| Instrumented B+T+M+E (s) | 16.61 / 151.39 (n=24) | 16.64 / 144.08 (n=12) |

### (b) Hybrid R01 (base production + head tests), plain against instrumented

Seconds. Pure build = the production revision's first build in a fresh workspace (cold); hybrid build = the incremental build after the overlay swap, test bundles deleted first (as revid); hybrid tests = the R01 selection from the PR report, revid's filters.

| PR | Round | Selection (ST/XC) | Plain pure build | Plain hybrid build | Plain hybrid tests | Cov pure build | Cov hybrid build | Cov hybrid tests | Merge+export | Hybrid build × | Hybrid B+T × (incl. M+E) | Pure build × |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| GraphQLSwift_DataLoader-37 | 1 | 38/0 | 20.8 | 3.5 | 3.5 | 20.9 | 3.5 | 3.8 | 0.08 | 0.99 | 1.04 | 1.00 |
| GraphQLSwift_DataLoader-37 | 2 | 38/0 | 20.7 | 3.5 | 3.5 | 20.9 | 3.5 | 3.5 | 0.08 | 1.00 | 1.01 | 1.01 |
| drewmccormack_Forked-27 | 1 | 148/17 | 36.4 | 4.5 | 5.6 | 39.4 | 4.6 | 5.6 | 0.28 | 1.02 | 1.04 | 1.08 |
| drewmccormack_Forked-27 | 2 | 148/17 | 36.9 | 4.5 | 5.7 | 41.7 | 5.1 | 6.0 | 0.27 | 1.13 | 1.12 | 1.13 |
| stephencelis_SQLite.swift-1319 | 1 | 0/1 | 12.1 | 2.7 | 1.7 | 12.0 | 2.7 | 1.7 | 0.06 | 1.00 | 1.02 | 0.99 |
| stephencelis_SQLite.swift-1319 | 2 | 0/1 | 11.6 | 2.7 | 1.6 | 12.2 | 2.6 | 1.7 | 0.06 | 1.00 | 1.03 | 1.06 |
| vapor_community_HTMLKit-222 | 1 | 0/356 | 147.8 | 11.5 | 16.8 | 123.7 | 9.8 | 15.6 | 2.73 | 0.85 | 0.99 | 0.84 |
| vapor_community_HTMLKit-222 | 2 | 0/356 | 121.3 | 9.7 | 15.4 | 126.2 | 9.7 | 15.3 | 2.70 | 1.01 | 1.11 | 1.04 |

| Figure | Median / p90 |
|---|---|
| Hybrid build × | 1.00 / 1.13 (n=8) |
| Hybrid build + selection tests × (incl. merge+export) | 1.03 / 1.12 (n=8) |
| Pure (production) cold build × | 1.02 / 1.13 (n=8) |
| Seconds added per instrumented hybrid | 0.20 / 2.64 (n=8) |
| Plain hybrid build ÷ plain pure build | 0.15 / 0.23 (n=8) |

Seconds added per instrumented hybrid range from -0.28 to 2.64. The SM-8 model in (d) counts a negative delta as 0.

### (c) SW-23 held-coverage mode: one instrumented run per held test (build reused)

Seconds per held test. Run = revid's single-test `swift test --skip-build --filter` (XCTest with `--parallel`) on the instrumented build with `LLVM_PROFILE_FILE`; M+E = merge + lcov export of the PR's changed production files; SwiftPM = the same run with `--enable-code-coverage`; direct = the bundle run without `swift test` (`xcrun xctest -XCTest` for XCTest, `swiftpm-testing-helper` for Swift Testing). Extrapolation = held count × median per-test (run+M+E), one side.

| PR | Tests (ST/XC) | Run | M+E | Run+M+E | SwiftPM path | Direct bundle run | Held (report) | Held mode, one side (s) | ÷ probe's plain B+T (no resolution) | ÷ E94 head B+T |
|---|---|---|---|---|---|---|---|---|---|---|
| GraphQLSwift_DataLoader-37 | 12/0 | 2.41 / 2.48 (n=12) | 0.08 / 0.08 (n=12) | 2.49 / 2.57 (n=12) | 2.53 / 2.56 (n=12) | 0.14 / 0.17 (n=12) | 38 | 95 | 3.12 | 2.84 |
| CaptureContext_swift_generic_color-5 | 0/12 | 1.24 / 1.26 (n=12) | 0.03 / 0.03 (n=12) | 1.27 / 1.29 (n=12) | 1.26 / 1.28 (n=12) | 0.20 / 0.20 (n=12) | 9 | 11 | 0.91 | 0.70 |
| vapor_community_HTMLKit-222 | 0/12 | 6.36 / 7.27 (n=12) | 0.82 / 0.87 (n=12) | 7.18 / 8.15 (n=12) | 13.93 / 15.53 (n=12) | 0.31 / 0.36 (n=12) | 355 | 2547 | 17.96 | 13.53 |
| apple_swift_homomorphic_encryption-196 | 12/0 | 3.44 / 4.09 (n=12) | 1.00 / 1.03 (n=12) | 4.46 / 5.11 (n=12) | 15.23 / 16.23 (n=12) | 0.15 / 1.00 (n=12) | 222 | 991 | 3.87 | 3.70 |
| elegantchaos_ChaosTesting-1 | 12/0 | 1.07 / 1.09 (n=12) | 0.03 / 0.03 (n=12) | 1.10 / 1.12 (n=12) | 1.09 / 1.12 (n=12) | 0.13 / 0.14 (n=12) | 0 | 0 | 0.00 | 0.00 |
| brightdigit_SwiftTube-23 | 10/0 | 1.86 / 1.89 (n=10) | 0.04 / 0.04 (n=10) | 1.91 / 1.93 (n=10) | 1.90 / 1.94 (n=10) | 0.14 / 0.14 (n=10) | 5 | 10 | 0.59 | 0.45 |
| ikhvorost_M3U8Decoder-5 | 0/12 | 1.16 / 4.69 (n=12) | 0.03 / 0.03 (n=12) | 1.19 / 4.72 (n=12) | 1.18 / 4.72 (n=12) | 0.20 / 3.76 (n=12) | 23 | 27 | 1.66 | 1.35 |
| sonmbol_KMPObservableBridge-11 | 0/12 | 1.15 / 1.58 (n=12) | 0.03 / 0.03 (n=12) | 1.18 / 1.61 (n=12) | 1.18 / 1.54 (n=12) | 0.20 / 0.55 (n=12) | 32 | 38 | 2.71 | 2.20 |
| KoichiroKAMADA_Yashima-7 | 12/0 | 1.08 / 1.10 (n=12) | 0.03 / 0.03 (n=12) | 1.11 / 1.13 (n=12) | 1.10 / 1.13 (n=12) | 0.14 / 0.16 (n=12) | 81 | 90 | 5.65 | 4.63 |
| openflocon_FloconSwift-7 | 12/0 | 1.10 / 1.14 (n=12) | 0.03 / 0.04 (n=12) | 1.13 / 1.17 (n=12) | 1.11 / 1.15 (n=12) | 0.14 / 0.14 (n=12) | 61 | 69 | 4.75 | 3.80 |
| stephencelis_SQLite.swift-1319 | 0/12 | 1.47 / 1.54 (n=12) | 0.05 / 0.05 (n=12) | 1.52 / 1.59 (n=12) | 1.53 / 1.55 (n=12) | 0.20 / 0.21 (n=12) | 467 | 710 | 33.67 | 26.63 |
| drewmccormack_Forked-27 | 10/2 | 2.38 / 2.48 (n=12) | 0.12 / 0.14 (n=12) | 2.51 / 2.62 (n=12) | 2.54 / 2.68 (n=12) | 0.14 / 0.22 (n=12) | 165 | 414 | 9.54 | 8.60 |

Both rounds picked the same tests except in vapor_community_HTMLKit-222 (picked anew in each round); n counts runs: 142 runs (142 direct runs).

| Figure (every sampled run) | Median / p90 |
|---|---|
| Instrumented single-test run (s) | 1.47 / 4.11 (n=142) |
| Merge + changed-file export (s) | 0.04 / 0.86 (n=142) |
| Per held test, run + M+E (s) | 1.51 / 4.95 (n=142) |
| Per held test, SwiftPM path (s) | 1.52 / 14.62 (n=142) |
| Per held test, direct bundle run (s) | 0.16 / 0.32 (n=142) |
| Held mode (one side) ÷ the probe's plain B+T, over PRs | 3.49 / 17.96 (n=12) |
| Held mode (one side) ÷ E94's head B+T, over PRs | 3.27 / 13.53 (n=12) |

### (d) SM-8: Tier 2 ÷ head build+test, without and with coverage

Tier 2 and head B+T from E94's timing block, the mean of guest.sh's two Tier 2 runs. Coverage terms from (a)–(c) for the same PR, measured on the head tree and applied to both pure sides. In place: the pure arms themselves are built and run instrumented (adds the build and test deltas plus merge+export, per side). Separate (SW-22's wording): an extra cold instrumented build + instrumented test runs + merge+export per side. Per-test: flagged ∪ new/modified rows (SW-23's default) that ran in a pure arm (rows NOT-RUN in both pure arms left out) × the PR's median per-test cost, on both sides (upper bound; an N row reads R11 only). Hybrids: + the instrumented hybrid's extra seconds (b) per hybrid that ran, PR's own figure where measured, else the (b) median. Held: + held count × the PR's median per-test cost (run + merge + export) on R11 alone (added and changed lines), on both sides (deleted lines read base-side coverage, WL-5), and on R11 with the direct bundle run's median in place of `swift test` (plus the same merge + export).

| PR | Report | Tier 2 (s) | Head B+T (s) | Plain × | Per-test rows (not-run) | Per-test term ÷ head B+T | + in place × | + separate × | + instrumented hybrids × (hybrids run) | Held | + held mode, R11 × | + held mode, both sides × | + held mode, R11, direct runs × |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| GraphQLSwift_DataLoader-37 | 2 rounds | 100.7 | 33.3 | 3.02 | 0 (0) | 0.00 | 3.11 | 4.93 | 3.12 (2) | 38 | 5.96 | 8.80 | 3.37 |
| CaptureContext_swift_generic_color-5 | 2 rounds | 37.3 | 16.4 | 2.28 | 0 (0) | 0.00 | 2.25 | 3.79 | 2.25 (0) | 9 | 2.95 | 3.65 | 2.38 |
| vapor_community_HTMLKit-222 | 2 rounds | 569.3 | 188.3 | 3.02 | 1 (0) | 0.08 | 3.12 | 4.63 | 3.14 (2) | 355 | 16.67 | 30.20 | 5.27 |
| apple_swift_homomorphic_encryption-196 | 2 rounds | 3060.4 | 268.2 | 11.41 | 1 (0) | 0.03 | 11.48 | 13.39 | 11.48 (0) | 222 | 15.18 | 18.87 | 12.43 |
| elegantchaos_ChaosTesting-1 | 2 rounds | 34.4 | 16.3 | 2.11 | 21 (0) | 2.84 | 4.96 | 6.46 | 4.96 (0) | 0 | 4.96 | 4.96 | 4.96 |
| brightdigit_SwiftTube-23 | 2 rounds | 46.7 | 21.1 | 2.21 | 0 (0) | 0.00 | 2.25 | 3.77 | 2.25 (0) | 5 | 2.70 | 3.15 | 2.29 |
| ikhvorost_M3U8Decoder-5 | 2 rounds | 45.9 | 20.3 | 2.26 | 0 (0) | 0.00 | 2.30 | 3.92 | 2.30 (0) | 23 | 3.64 | 4.99 | 2.56 |
| sonmbol_KMPObservableBridge-11 | 2 rounds | 39.6 | 17.2 | 2.31 | 0 (0) | 0.00 | 2.30 | 3.92 | 2.30 (0) | 32 | 4.50 | 6.70 | 2.73 |
| KoichiroKAMADA_Yashima-7 | 2 rounds | 44.0 | 19.4 | 2.26 | 0 (0) | 0.00 | 2.25 | 3.89 | 2.25 (0) | 81 | 6.88 | 11.52 | 2.96 |
| openflocon_FloconSwift-7 | 2 rounds | 54.1 | 18.1 | 2.99 | 5 (0) | 0.62 | 3.60 | 5.20 | 3.61 (1) | 61 | 7.41 | 11.21 | 4.19 |
| stephencelis_SQLite.swift-1319 | 2 rounds | 82.2 | 26.7 | 3.08 | 9 (8) | 0.11 | 3.23 | 4.82 | 3.24 (2) | 467 | 29.87 | 56.50 | 7.59 |
| drewmccormack_Forked-27 | 2 rounds | 155.7 | 48.1 | 3.24 | 0 (0) | 0.00 | 3.35 | 5.15 | 3.38 (2) | 165 | 11.98 | 20.58 | 4.30 |

| Multiplier | Median / p90, every PR | Median / p90, PRs with no TIMEOUT cell |
|---|---|---|
| Tier 2, no coverage | 2.65 / 3.24 (n=12) | 2.31 / 3.08 (n=11) |
| + pure-arm coverage, in place | 2.64 / 3.35 (n=12) | 2.30 / 3.12 (n=11) |
| + pure-arm coverage, separate build | 4.24 / 5.15 (n=12) | 3.92 / 4.93 (n=11) |
| + pure-arm coverage, in place, + per-test | 3.12 / 4.96 (n=12) | 3.11 / 3.60 (n=11) |
| + pure-arm coverage, separate build, + per-test | 4.72 / 6.46 (n=12) | 4.63 / 5.20 (n=11) |
| + instrumented hybrids | 3.13 / 4.96 (n=12) | 3.12 / 3.61 (n=11) |
| + held-coverage mode, R11 only | 6.42 / 16.67 (n=12) | 5.96 / 16.67 (n=11) |
| + held-coverage mode, both pure sides | 10.01 / 30.20 (n=12) | 8.80 / 30.20 (n=11) |
| + held-coverage mode, R11 only, direct bundle runs | 3.78 / 7.59 (n=12) | 3.37 / 5.27 (n=11) |

PRs in (d): 12. Tier 2, head B+T, per-test rows, held tests and hybrids run are each PR's mean over its rounds. The per-test term alone (both sides, an upper bound) ranges from 0.00 to 2.84× head B+T.

Pure-arm coverage, in place, adds a median 0.03× head B+T (-0.03 to 0.11).

Pure-arm coverage, in place with per-test runs, adds a median 0.08× head B+T (-0.03 to 2.85).

Pure-arm coverage, separate build, adds a median 1.62× head B+T (1.51 to 1.95).

Load average (1 min) across every timed step: median 2.40, max 9.60, min 1.37.

Non-zero exits: apple_swift_homomorphic_encryption-196-r1/cov spm-test-st exit 125; apple_swift_homomorphic_encryption-196-r1/cov test-st exit 125; apple_swift_homomorphic_encryption-196-r1/plain test-st exit 125; apple_swift_homomorphic_encryption-196-r2/cov spm-test-st exit 125; apple_swift_homomorphic_encryption-196-r2/cov test-st exit 125; apple_swift_homomorphic_encryption-196-r2/plain test-st exit 125; vapor_community_HTMLKit-222-r1/R01/cov hybrid-test-xc exit 1; vapor_community_HTMLKit-222-r1/R01/plain hybrid-test-xc exit 1; vapor_community_HTMLKit-222-r1/cov spm-test-xc exit 1; vapor_community_HTMLKit-222-r1/cov test-xc exit 1; vapor_community_HTMLKit-222-r1/plain test-xc exit 1; vapor_community_HTMLKit-222-r2/R01/cov hybrid-test-xc exit 1; vapor_community_HTMLKit-222-r2/R01/plain hybrid-test-xc exit 1; vapor_community_HTMLKit-222-r2/cov spm-test-xc exit 1; vapor_community_HTMLKit-222-r2/cov test-xc exit 1; vapor_community_HTMLKit-222-r2/plain test-xc exit 1

