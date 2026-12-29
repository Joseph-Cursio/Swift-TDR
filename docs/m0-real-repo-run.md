# M0 real-repository run

What `revid pr` did on 20 merged PRs of ten public SwiftPM packages, what that cost, which revid
defects it exposed (fixed as E84–E89 in `docs/execution-decisions.md`, then E90–E94 after the v2
reruns and E95 after the v3 reruns, or left open), and what the M0 probes measured for the **[U]** items of §12 that the §16 M0 row lists.

This is **not** the M0 corpus. The PRs were picked by hand, two per package, on one machine and one
toolchain. No figure below is a corpus figure for VA-7, SM-13 or NFR-15; each is a single
observation, given so the corpus study knows what to expect and what to record.

## Setup

| Item | Value |
|---|---|
| Machine | Apple M1, 8 cores, 16 GB, macOS 27.3 (26C5047e), arm64 |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1, clang-2100.3.34.1), swift-driver 1.168.6 |
| revid v1 | Release build before the fixes (`--version` 0.1.0-dev), schema 1.2 |
| revid v2 | Release build of the working tree with E84–E89 as first written, before the review amendments (`--version` 0.1.0-dev), schema 1.2 |
| revid v3 | Release build of the working tree with E84–E89 as amended and E90–E94 (`--version` 0.1.0-dev), schema 1.3, with the timing block (E94); five PRs rerun (see "v3 reruns") |
| Command | `revid pr --package-path <clone> --base <first parent> --head <merge commit> --format json`, Tier 2, no `.revid.yml` in any package, profile defaults |
| Resolution | Packages with no `Package.resolved` resolved under EX-10's cutoff, set to the run date (2026-12-01), not the PR's merge date |
| Timing | Wall seconds from the driver script (`date +%s` around the command); `/usr/bin/time` for a few runs. The v1 and v2 JSON has no per-arm timings; v3's has E94's `timing` block |

**How the PRs were chosen.** For each package, the 40 most recent merged PRs were listed and two
were picked by hand: where one existed, a PR that adds or changes tests next to a production fix,
and a production-only PR. Base is the merge commit's first parent, head the merge commit. The
choice favours PRs with Swift changes and test changes, so shares such as "PRs with a test change"
describe this selection, not the population.

| Package | PRs | Base / head of the first PR | Base / head of the second PR |
|---|---|---|---|
| apple/swift-algorithms | 224, 246 | `cdc909b` / `401145b` | `34eec0d` / `acb4100` |
| apple/swift-argument-parser | 961, 933 | `93c6888` / `f29e03f` | `41a7ff2` / `54f29fe` |
| apple/swift-numerics | 352, 358 | `20a774f` / `a7d826e` | `8a65bea` / `20fe3d7` |
| apple/swift-system | 412, 367 | `402eb4b` / `77882a1` | `6a63f08` / `755a5b4` |
| apple/swift-async-algorithms | 451, 399 | `d9c2681` / `cbde9ae` | `103f5e5` / `2971dd5` |
| apple/swift-log | 522, 496 | `109c380` / `4038b6a` | `7af2de1` / `3ffafb9` |
| apple/swift-http-types | 155, 150 | `46573d5` / `bff4b69` | `dfebed0` / `6c8ca82` |
| swift-server/swift-service-lifecycle | 250, 265 | `0c3343f` / `7f9326b` | `38a43c7` / `65771b6` |
| pointfreeco/swift-custom-dump | 170, 166 | `924df7d` / `90ca35c` | `b9b59eb` / `18de357` |
| pointfreeco/swift-case-paths | 248, 216 | `5ce3b8e` / `794f4b0` | `19b7263` / `bf90fbe` |

All 20 PRs ran with v1. The 10 PRs that the fixes affected most were then rerun with v2 as JSON.
swift-system 412 was not among them; it was checked with v2 as text output while fixing (the
"spot check" below).

## Per-run results

Classes: U unchanged, N new, M modified (assertive or input), S support-affected. Arms: "4 ran"
means all four built and ran (a hybrid may still run 0 tests); "HI" means R01 and R10 were
HARNESS-INCOMPATIBLE; "EX-13" means the hybrids were not run because the base was broken.
Headline columns: rows that change outcome, discriminating, held, indeterminate. Every run, v1 and
v2, exited 0 (RP-8: the report was written), including the two whose base or head did not build.

| Package | PR | Wall v1 (s) | Arms v1 | DNC cells v1 | Rows (U/N/M/S) | Headline v1 (chg/disc/held/indet) | Wall v2 (s) | Headline v2 (chg/disc/held/indet) |
|---|---|---|---|---|---|---|---|---|
| swift-algorithms | 224 | 61 | 4 ran, R01 1 repair round | 12 DNC(unit) | 212/12/0/0 | 0/0/212/0 | – | – |
| swift-algorithms | 246 | 53 | 4 ran (hybrids 0 tests) | 0 | 212/0/0/0 | 0/0/212/0 | – | – |
| swift-argument-parser | 961 | 75 | HI | 0 | 300/8/0/263 | 0/0/278/271 | 180 | 2/2/541/0 |
| swift-argument-parser | 933 | 79 | HI | 0 | 563/0/0/0 | 0/0/541/0 | 82 | 0/0/541/0 |
| swift-numerics | 352 | 55 | HI | 0 | 76/0/0/13 | 0/0/60/29 | 118 | 2/0/68/19 |
| swift-numerics | 358 | 55 | HI | 0 | 89/0/0/0 | 0/0/70/19 | – | – |
| swift-system | 412 | 55 | HI | 0 | 130/0/1/0 | 0/0/94/37 | spot check | 1/1/94/36 |
| swift-system | 367 | 40 | HI | 0 | 93/0/0/0 | 0/0/78/15 | 41 | 0/0/78/15 |
| swift-async-algorithms | 451 | 68 | HI | 0 | 0/3/0/358 | 0/0/0/361 | 162 | 2/1/358/91 |
| swift-async-algorithms | 399 | 47 | R00 build-failed, EX-13 | 348 DNC(target) | 348/0/0/0 | base broken, 0/0/0/348 | – | – |
| swift-log | 522 | 30 | HI | 0 | 172/2/0/0 | 0/0/172/2 | 60 | 2/2/172/0 |
| swift-log | 496 | 29 | HI | 0 | 164/0/0/0 | 0/0/164/0 | 31 | 0/0/164/0 |
| swift-http-types | 155 | 29 | HI | 0 | 44/6/0/0 | 0/0/44/6 | – | – |
| swift-http-types | 150 | 28 | HI | 0 | 44/0/0/0 | 0/0/44/0 | – | – |
| swift-service-lifecycle | 250 | 61 | HI | 0 | 72/1/0/0 | 0/0/72/1 | – | – |
| swift-service-lifecycle | 265 | 69 | 4 ran (hybrids 0 tests) | 0 | 75/0/0/0 | 0/0/75/0 | – | – |
| swift-custom-dump | 170 | 45 | HI | 0 | 105/0/6/0 | 0/0/102/9 | 163 | 6/5/102/3 |
| swift-custom-dump | 166 | 27 | HI, R11 build-failed | 110 DNC(target) | 0/0/0/110 | 0/0/0/110 | 28 | 0/0/0/110 |
| swift-case-paths | 248 | 120 | HI | 0 | 102/1/0/25 | 0/0/101/27 | 215 | 1/1/126/1 |
| swift-case-paths | 216 | 125 | 2 ran (1 repair round each), EX-13 | 54 DNC(unit), 66 DNC(collateral), 32 CRASH | 122/0/0/0 | base broken, 0/0/0/122 | – | – |

v2 changed the row count of swift-async-algorithms 451 from 361 to 452: v1 read the wrong manifest
and missed the AsyncStreamingTests target (91 rows, all NOT-RUN because the `UnstableAsyncStreaming`
trait is off by default).

**Totals (v1, 20 PRs).** 3,732 rows. 1,357 indeterminate (36.4%): 687 H1 from hybrids gated by a
manifest that had not changed (the E86 defect), 470 B1 (two broken bases), 110 H1 from a real
manifest change whose head did not build, and 90 config-dependent rows that read NOT-RUN or XFAIL
in both pure arms. No row changed outcome in any v1 run.

**SM-5 indeterminate rate on the 10 rerun PRs** (indeterminate ÷ non-unchanged rows): 789 of 789
(100%) with v1; 113 of 789 (14.3%) with v2. Of the 113, 110 are swift-custom-dump 166 (a real
manifest change, SW-9, with a head that does not build) and 3 are swift-numerics 352 support rows
that read NOT-RUN on macOS.

**EX-5 repetitions (v2).** 15 rows were repeated (3 fresh-process runs each): 6 in custom-dump 170,
2 each in argument-parser 961, async-algorithms 451, swift-log 522 and numerics 352, 1 in
case-paths 248. No v1 row was repeated, because no v1 row had a hybrid cell.

## Buildability (SM-13, VA-7 framing)

Base and head built on Swift 6.4, with dependencies resolved per EX-10, for 18 of the 20 PRs (90%).
17 of 20 (85%) built and compiled every test file without repair. Unbuildable PRs stay in every
denominator below as an exclusion count.

| Outcome | PRs | Cause (§16 M0 categories) |
|---|---|---|
| Base and head build and test, no repair | 17 | – |
| Both build; one test file per side needs compile repair (SW-11) | 1 (case-paths 216) | compiler or language change: `DeprecatedTests.swift` gets 136 type-check errors on 6.4 |
| Base does not build | 1 (async-algorithms 399) | compiler or language change: Swift 6.4 region-isolation error on a `sending` result, the error the PR fixes |
| Head does not build | 1 (custom-dump 166) | compiler or language change: the head manifest calls `treatAllWarnings(as:)`, unavailable to its 6.1 PackageDescription under the 6.4 compiler |
| Dependency resolution failed | 0 | three packages (algorithms, async-algorithms, service-lifecycle) had no `Package.resolved` and resolved under the cutoff without failure |
| Platform | 0 | – |

Package-level data that does not make a PR unbuildable but does affect rows:

- swift-argument-parser: 22 tests (GenerateManualTests, GenerateDoccReferenceTests) fail at every
  revision because `swift build --build-tests` with the swiftbuild system does not build the
  plugin-only executables they run (SwiftPM issue 10442; the repository's CI pre-builds them).
  Reproduced without revid. Cause category: other (SwiftPM build graph). revid reads them U4. (On 6.4.4 they pass.)
- swift-case-paths 216: 16 expected-failure tests crash with SIGBUS in both pure arms, inside
  xctest-dynamic-overlay 1.x's `TypeInfo.fullyQualifiedNameComponents` under `_currentTestID()`
  (from the crash reports). An environment issue of the old dependency, not of the PR.

**Test-change share (VA-7's static screen).** 9 of 20 drawn PRs (45%) have a new or modified test
row; 9 of 18 buildable PRs. Exclusions: 2 (compiler or language change), neither with a new or
modified test. swift-numerics 352 changes tests only inside helper methods, which D9 reads as
support, so it is not counted (since E106 its helpers fold into their tests, so it counts
in the rerun at f9af224). The selection favoured test-changing PRs, so 45% says nothing about
VA-7's "> 50% of PRs have no test change" threshold.

**What the new and modified tests did (after the fixes).** In the 7 PRs where revid ran the hybrids
on new or modified tests (v2, or v1 where all four arms ran), 33 tests:

| Reading | Tests | Where |
|---|---|---|
| Discriminating: N1, M3, M5 | 12 | N1: 961 (2), 451 (1), 522 (2), 248 (1); M3: 170 (5); M5: 412 (1) |
| Pass on both: N3 | 7 | 961 (6), 451 (1) |
| N2, new API that does not compile on old code | 12 | 224 |
| N1i, fails on old code for an incidental reason | 1 | 451 (a revid defect, fixed by E90: v3 reads N1) |
| M4, loosened to pass | 1 | 170 |

12 of 33 (36%) discriminate; 13 of 33 (39%) with E90, as the v3 rerun of 451 reads. The 7 new tests of http-types
155 and service-lifecycle 250 were not measured by revid (v1 gated their hybrids and they were not
rerun); a manual R01 showed 1 of the 6 in 155 failing on old code and the 1 in 250 hanging there.
(Rerun at f9af224: 1 N1 and 5 N3 in 155, and a TIMEOUT that reads N1i in 250; see `docs/m0-measurements.md`, "Twenty pull requests of real packages".)
VA-7 reads this share over bug-fix and behaviour-change PRs only, with PR types labelled blind; no
such labelling was done here.

## Cost

The v1 and v2 JSON records no per-arm build or test time, so the cost study (NFR-15: median and
p90; NFR-20: header timing) cannot be read from those reports. Every number in this section is
either whole-run wall time or a separate probe; E94's per-arm timings from the v3 reruns are under
"v3 reruns".

**Whole-run wall time.**

| Set | n | Median (s) | p90 (s, nearest rank) | Range (s) |
|---|---|---|---|---|
| v1, all runs (hybrids mostly gated, so mostly R00 + R11) | 20 | 55 | 79 | 27–125 |
| v2 reruns | 10 | 100 | 180 | 28–215 |
| Runs where every arm with rows to run ran (v2, plus v1 224, 246, 265) | 12 | 75.5 | 180 | 31–215 |

**What the hybrids added.** In the six PRs where v2 built hybrids with a non-empty selection, the
v2 run took 1.79–3.62× the v1 run of the same PR (median 2.26×), +30 to +118 s (median +94.5 s):
argument-parser 961 75 → 180 s, numerics 352 55 → 118, async-algorithms 451 68 → 162, swift-log 522
30 → 60 (R01 only), custom-dump 170 45 → 163, case-paths 248 120 → 215. The delta holds the hybrid
swaps and builds, the hybrid and partner selection runs (EX-2, EX-6) and the EX-5 repetitions.
Where E88 skipped both hybrids (933, 367, 496) the rerun differed from v1 by 1–3 s. Before E88,
service-lifecycle 265 swapped and rebuilt both hybrids for an empty selection (69 s, against 61 s
for its sibling PR 250 with the hybrids gated).

**Overlay-swap incrementality (SW-8 [U]).** A probe replicated revid's swap on seven PRs:
export with fresh modification times, cold `swift build --build-tests --build-system swiftbuild`,
then the hybrid swap (delete the changed test roots, write the other revision's), then the swap back
for the pure partner. Dependencies were resolved beforehand; one sample each, build only.

| PR | Cold (s, objects) | No-op (s) | Hybrid swap (s, objects rebuilt) | Swap back (s) | Changed files only (s) | Swap ÷ cold |
|---|---|---|---|---|---|---|
| swift-log 522 | 8.1 | 1.3 | 1.9 | 1.9 | 1.6 | 0.23 |
| swift-algorithms 224 | 10.7 (70) | 1.2 | 2.0 (build fails, 0) | 2.9 | 1.7 (fails) | 0.19 |
| swift-argument-parser 961 | 23.8 (142) | 1.4 | 9.7 (2) | 9.5 | 9.7 | 0.41 |
| swift-numerics 352 | 11.4 (60) | 1.2 | 2.2 (1) | 2.2 | 2.2 | 0.19 |
| swift-service-lifecycle 250 | 13.8 (248) | 1.5 | 3.8 (1) | 3.7 | 3.6 | 0.28 |
| swift-custom-dump 170 | 11.6 (73) | 1.2 | 2.5 (2) | 2.5 | 2.3 | 0.22 |
| swift-http-types 155 | 8.6 (23) | 1.2 | 3.1 (1 of 24) | 2.7 | 1.8 | 0.36 |

- Swaps do not defeat incremental builds: rewriting whole roots with fresh modification times
  recompiled only the objects of files whose content changed, at about the cost of writing only the
  changed files. A hybrid build cost 0.19–0.41 of a cold build (median 0.23); the swap back cost
  about the same again. NFR-16 (hybrids reuse their revision's production build) holds in these
  samples.
- SW-8's estimate (about 2 full builds + 2 test-target rebuilds + repair rounds) undercounts by the
  two swap-backs EX-6's partner reruns need: in build time, Tier 2 came to about 2 cold builds +
  4 × 0.23 cold builds in these samples.
- In argument-parser 961 most of the 9.7 s was not object compilation (2 objects rebuilt); linking
  or module re-emission is likely, not broken down.

**NFR-15 (Tier 2 ≤ 3× a cold head build + test when this ran; since 2026-12-29 a median ≤ 4× and a p90 ≤ 6×).** Not measurable from this run: no cold head
build + test was timed under revid's conditions. As a bound only, revid's Tier 2 wall time over the
probe's cold build-only time was 5.7× (algorithms 224), 7.4× (swift-log 522), 7.6× (argument-parser
961), 10.4× (numerics 352) and 14.1× (custom-dump 170). These ratios overstate the NFR-15 ratio,
because the denominator has no test run and no dependency resolution and the numerator includes two
exports, two resolutions and EX-5 repetitions. The v3 reports carry E94's head build+test and
multiplier (451 4.89×, 522 3.93×, 367 2.21×, 933 1.91×; see "v3 reruns"), single observations
whose denominator has a fresh build directory but warm SwiftPM caches.

**Repair rounds (SW-11).** 3 rounds in 80 v1 arm slots, each a single round: algorithms 224 R01
(14 diagnostics, 1 file emptied, its 12 tests DNC(unit)) and case-paths 216 R00 and R11 (136
diagnostics each, 1 file emptied). No run needed a second round; no target was left unbuilt by
repair.

**DNC rates.** Rows with any DNC cell: 530 of 3,732 (14.2%), of which 458 are two whole-arm build
failures (DNC(target): 399's base, 166's head). DNC(unit) or DNC(collateral) rows: 72 of 3,732
(1.9%), in 2 of 20 PRs.

**Crash reruns (EX-9, SW-19).** No isolated rerun happened in any of the 30 runs. The only CRASH
cells (case-paths 216, 16 per pure arm; swift-system 412's R01 in the v2 spot check) came from
XCTest under `--parallel`, which already runs one process per test. Crash-rerun cost on real
packages is therefore still unmeasured; SW-19's 0.8 s is the trivial probe's.

## M0 [U] measurements from the probes

Raw captures were kept outside the repository; nothing in it was changed by the probes.

**1. Backtraces in Swift Testing issue events (`stack_frames`, WL-1, §11).**
- `swift test --event-stream-version` accepts 0, 1, 6.2, 6.3 and 6.4 on Swift 6.4. Versions 0, 1
  and 6.2 write record version "0"; 6.3 and 6.4 write "6.3.0" and "6.4.0". 6.5 and 99 need
  `--experimental-event-stream-version`, which accepts 99 and rejects 6.5.
- At 6.3 and 6.4 the issue object has only `isFailure`, `isKnown`, `severity` and
  `sourceLocation`: no backtrace field. Versions 0, 1, 6.2 and experimental 99 carry
  `issue._backtrace`, raw return addresses with no image list, UUID or symbol, which cannot be
  symbolicated after the process exits and is underscored (SW-2 excludes it).
- **`stack_frames` is false for Swift Testing on 6.4.** A failing `#expect` inside a helper reports
  the helper's line, not the calling test's, and nothing ties it back to the call site.

**2. Symbolicated production backtrace from an isolated CRASH rerun.**
- Under revid's environment, stderr has only the `fatalError` line
  (`Logging/Locks.swift:314: Fatal error: …`) and SwiftPM's "exited with unexpected signal code 5".
  The event stream has `testStarted` and no issue or `testEnded`; the xUnit file has
  `<failure message="failure">`.
- ReportCrash writes a fully symbolicated `.ips` report (production frame and test frame with file
  and line) about 2 s later, into the real `~/Library/Logs/DiagnosticReports` despite the HOME
  redirect. It has no test name, no argv and no `fatalError` message, and names a pid revid never
  sees (the test process is a child of `swift test`). Matching a report to a test would go by time
  window and frame symbols.
- Reports are capped: case-paths 216 had 32 crashing processes and DiagnosticReports got 10
  reports (5 per burst). One report per crash cannot be assumed.
- With `SWIFT_BACKTRACE=enable=yes,interactive=no` (revid does not set it), the test process prints a
  symbolicated backtrace with file:line:col for both frames to stderr, on both channels. swift and
  swiftpm themselves then print about 8 lines saying backtrace-on-crash is not supported for
  privileged executables.

**3. SW-1a known-issue shape.**
- Swift Testing 6.4, non-intermittent `withKnownIssue` with nothing recorded: one `issueRecorded`
  with `{isFailure: true, isKnown: false, severity: "error"}` and message
  `{symbol: "fail", text: "Known issue was not recorded"}`, located at the trailing closure. Only the
  message text tells it from an ordinary failure; `ObservedIssue.knownIssueNotRecordedMessage`
  matches that text. A recorded known issue reads `{isFailure: false, isKnown: true}`. A `matching:`
  that matches nothing gives two failure issues (the unmatched one and "Known issue was not
  recorded"). Intermittent with nothing recorded gives no issue; the test passes.
- XCTest under `--parallel`: a strict unmatched `XCTExpectFailure` is `<failure message="failure">`
  in xUnit; only the console says "Expected failure '…' but none recorded", which
  `XCTestResultReader` matches. A matched expected failure and a non-strict unmatched one both read
  as a plain pass with no marker (SW-3's lossy pass). The console adds noise lines
  "XCTExpectFailure: ignoring unmatched expected failure issue".

**4. Overlay-swap incrementality.** See Cost.

**5. Effective locale and home redirect (§12.6, EX-10).** A probe package run through `revid pr`
(the machine's settings: AppleLocale en_US, time zone America/Chicago):

| Value seen by the test process | Under revid | §12.6 expectation |
|---|---|---|
| `Locale.current` | en_US (same as without revid) | en_US_POSIX: does not follow `LC_ALL` on macOS |
| `TimeZone.current` | "GMT" (UTC offsets) | `TZ=UTC` honoured, spelled GMT |
| `NSHomeDirectory()` | fresh per invocation under the arm's scratch directory | follows the redirect |
| `NSTemporaryDirectory()` | the developer's own `/var/folders/…/T/` | does not follow `TMPDIR` (confirms E15) |
| `UserDefaults(suiteName:)` writes | the real `~/Library/Preferences` | cfprefsd ignores HOME and CFFIXED_USER_HOME |
| Legacy default keychain (`SecKeychainCopyDefault`) | -25307, no default keychain | the lookup follows the redirect; SecItem was not probed |

- `AppleLocale` cannot be pinned through "the per-arm home's global defaults": cfprefsd reads the
  developer's global domain. `swift test … -- -AppleLocale en_US_POSIX` is rejected ("2 unexpected
  arguments"); running the bundle with `xcrun xctest -XCTest <id> -AppleLocale en_US_POSIX <bundle>`
  gives en_US_POSIX. Pinning it needs direct bundle invocation; the Swift Testing helper was not tried.
- The fingerprint records the variable, not the effective value ("LC_ALL=en_US_POSIX, AppleLocale
  not set"); §12.6 and EX-10 ask for the effective locale (here en_US). Open.

**Not measured in this run:** the Linux stream (SW-26), the macOS isolation mechanism (NFR-10),
coverage cost (SM-8), changed-line mutation cost, SW-20's shrink-under-watchdog question, VA-8's
per-commit cost, VA-9's randomised-row counts, peak disk (NFR-19), and crash-rerun cost (no rerun
happened). Coverage cost, changed-line mutation cost, SW-20, peak disk, crash-rerun cost
on two real packages, the SecItem and AppleLocale checks, and these probes rerun from committed
packages were measured afterwards, and later the Linux stream: see `docs/m0-measurements.md`.

## revid defects found and fixed (E84–E89)

The 15 defect reports from the first runs reduce to 8 issues; 6 were revid defects and are fixed.

| Decision | Defect | PRs affected in v1 | After the fix |
|---|---|---|---|
| E86 (amends E27) | A manifest that is not static but byte-identical at base and head gated both hybrids, labelled "package-level manifest difference (SW-9)" | 14 of the 18 runs that reached the hybrids: 961, 933, 352, 358, 412, 367, 451, 522, 496, 155, 150, 250, 170, 248 | No package-level gate for an unchanged manifest that reads no files (`FileReadFinder`: `FileManager`, or an initializer's `contentsOf:` / `contentsOfFile:`); per-target gates still run on the convention layout, where a gated `.revid.yml` support target gates every test target; the label names a difference only when there is one |
| E85 | A read-only `for target in package.targets { … swiftSettings … }` loop, or a top-level `package.targets.append(…)`, made a manifest not static | 522, 155, 170, 250, 961 | Read statically (`SettingsLoop`, `PackageCallFinder`) when the loop sets only settings and reads `name` / `type` only where they cannot be assigned |
| E84 | `ManifestSelection` picked `Package@swift-X.swift` below a newer, supported `Package.swift`, unlike SwiftPM | 451, 399, 496, 248, 166 | Follows SwiftPM's `findManifest`: `Package@swift-6.4.0`, `-6.4` or `-6.swift` if present, otherwise the newest candidate only when it declares a newer tools version than `Package.swift` (equal versions read `Package.swift`); 451 gains the AsyncStreamingTests target (91 rows) |
| E87 (amends E44) | A doc-comment-only change mapped to the enclosing type and over-linked | 933, 250, 155 | A change run with no code line on either side maps to no symbol; code replaced by a comment, and `/*` `*/` lines added around code or removed from it, still map to the code's declaration |
| E88 | Hybrids were swapped and built for an empty selection | 265 (+8 s against its sibling PR) | No swap, no build; the arm reads ran with 0 tests |
| E89 | SwiftPM's `TemporaryDirectory.XXXXXX` paths made the JSON differ between runs (NFR-1) | 166 (221 lines differed between two runs) | `/TemporaryDirectory.` plus SwiftPM's six random characters scrubbed, before NO-2's log bound; two v2 runs are byte-identical (`cmp`) |

A review of the fixes then amended five of them; the "After the fix" column describes the amended
code. E84 now takes an exact-key manifest (`Package@swift-6.4.0.swift`, `-6.4` or `-6`) without
comparing tools versions, reads `Package.swift` when the versions are equal, and parses the
specification as SwiftPM's `ToolsVersionParser` does. E85 accepts `name` and `type` only in read
positions (a tuple assignment or an `inout` operator makes the loop not static). E86 no longer
counts a method label such as `append(contentsOf:)` as a file read, and under the convention
fallback a gated `.revid.yml` support target gates every test target. E87 maps code replaced by a
comment, and code commented out or uncommented by `/*` `*/` lines, to the code's declaration. E89
matches only a `/TemporaryDirectory.` path component with six characters, and scrubs before a log
is cut to NO-2's bound. The v2 reports above come from the build before these amendments and were
not rerun. On these 20 PRs the amended E84 picks the same manifest at every revision: no revision
has an exact-key file or a candidate whose tools version equals `Package.swift`'s (swift-log 6.2
beside 6.1, swift-async-algorithms 6.2 beside 5.8, swift-case-paths 6.0 beside 5.9 and, in 216,
5.9 beside a 6.0 candidate, which is still read; swift-custom-dump 6.1 beside 5.9). No package's
manifest uses `FileManager` or an initializer's `contentsOf:`; the `append(contentsOf:)` calls in
argument-parser, case-paths and custom-dump sit in manifests E85 reads as static. The E87 and E89
amendments can change linkage of comment-delimiter edits and the bytes of a cut log tail; neither
was measured here.

Effect on outcomes, from the v2 reruns and spot checks: swift-log 522's two new tests read N1 (v1
H1); argument-parser 961's two targeted tests read N1 and its 6 guards N3 (v1: 271 H1 rows);
custom-dump 170's five expectation changes read M3 and one test reads M4 "Loosened to pass" (both
new assertions are substrings of the old output); case-paths 248's new test reads N1;
async-algorithms 451 reads one N1 and one N1i (see below); swift-system 412's modified test reads M5
with an R01 CRASH (spot check). In each case the hybrid cell matches a manual R01 run made before
the fix where one exists (522, 412, 352).

Checks on the working tree with the amended fixes and this report: `swift test` passed (487, 462
and 36 tests in the three test runs); `swiftlint lint --quiet` printed nothing; `swift run doc-lint`
resolved every reference; `REVID_E2E=1 swift test --filter EndToEnd` passed (30 tests in 7 suites,
including the hybrid end-to-end tests `unchangedDynamicManifest` and `emptySelectionSkipsSwap`), and
so did `REVID_E2E=1 swift test --filter UseCaseAcceptance` (UC-1 to UC-4).

## Defects from the v2 reruns, fixed (E90–E94)

The v2 reruns left five open items in this report; all five are fixed. The decisions are in
`docs/execution-decisions.md` under "Open defects from the real-repository run".

| Decision | Defect (v2) | PRs affected | After the fix (v3 rerun) |
|---|---|---|---|
| E90 (amends E8) | A `#fileID`-spelled XCTest issue path (`AsyncAlgorithmsTests/TestDebounce.swift`, from a helper's `file: StaticString = #file` in Swift 6 mode) was not matched to the test file, so a failure inside the test's own body read outside: N1i instead of N1 | 451 | `FileIDIndex` resolves `<module>/<File>.swift` to the package path when exactly one Swift file of the test's own target has that name; `test_upstreamFailureWithoutOutstandingDemand` reads FAIL@A at `Tests/AsyncAlgorithmsTests/TestDebounce.swift:69` and N1, and the headline discriminating 2 (v2: 1) |
| E91 (amends E27, E86) | Two notions of "static": the drift gate also refused `FileManager`, `ProcessInfo` and `Context`, which the layout accepted, so the header said both "targets read from Package.swift" and "the manifest is not static", and any manifest change would have gated every hybrid cell | 451 (latent) | One notion (`ManifestReader` reads the targets); dependency statements that use nothing the manifest declares are left out of "code outside Package(...)"; 451's header has the "targets read" line only |
| E92 (amends E86, E88) | A skipped or empty hybrid still got "R01 ran 0 test(s) … R11 ran the same selection" and, in 367, the E86 line said the hybrids swap the convention roots when neither swapped | 933, 367, 496, 522's R10; algorithms 224's all-DNC selection | "R01 was skipped: no row is meaningful in it, so its test tree was not swapped in, no test ran in it and R11 ran no selection for it (EX-2, EX-6)"; no `selection` on either arm of a skipped pair; the E86 line names only hybrids that swapped (367 has none); the partner clause says when the partner did not run the selection |
| E93 (amends E53, E89) | The DNC(target) log tail kept the machine's `$TMPDIR` root, and each of the 110 R11 cells carried its own copy of the build log | 166 | The temporary-directory root reads `<tmp>`; the build log is stated once, as R11's `build_log` (schema 1.3); no `/var/folders` in any v3 output; 831,055 bytes with the timing block (v2: 1,082,261) |
| E94 | No per-arm build or test timings (the old gap 8), so NFR-15 and SM-8 could not be read from runs | all | A separate timing block (text, comment, JSON `timing`): per arm, export, resolution, swaps, first build with repair rounds, re-entry builds, test runs per channel, selection runs, EX-9 reruns and EX-5 repeats; classification, findings, total, R11's head build+test and the multiplier. NFR-20 still has nothing to time (no static provider) |

## v3 reruns (E90–E94)

`revid-v3` (release build of the working tree) reran five PRs with the command above, JSON for each
and text once for async-algorithms 451; custom-dump 166 ran twice. Every run exited 0.

**The machine slept during some runs.** The lid was closed (`AppleClamshellState` Yes) and
`pmset -g log` shows maintenance sleeps, two of them "Dark Wake Thermal Emergency". E94's clock
(`ContinuousClock`) counts sleep, as E94 says, so a run that slept shows the sleep inside whichever
phase was running. The figures below come only from runs with no sleep inside the timed part; the
others are listed with the sleep they contain.

| PR | Wall (s) | Sleep inside the run | Total (s) | Head build+test (s) | Multiplier | Headline (chg/disc/held/indet) |
|---|---|---|---|---|---|---|
| async-algorithms 451 (JSON) | 166 | none | 162.7 | 33.3 | 4.89× | 2/2/358/91 |
| custom-dump 166 (JSON, 2nd run) | 29 | none | 26.8 | – (R11 build-failed) | – | 0/0/0/110 |
| argument-parser 933 (JSON, rerun) | 92 | 9 s (thermal) | 88.8 | 46.6 | 1.91× | 0/0/541/0 |
| swift-system 367 (JSON) | 42 | none | 40.2 | 18.2 | 2.21× | 0/0/78/15 |
| swift-log 522 (JSON) | 51 | none | 49.5 | 12.6 | 3.93× | 2/2/172/0 |

The headlines match v2 except 451, whose discriminating count rose from 1 to 2 (E90).

**Per-arm timings** (seconds; "first build" counts the `swift build` processes, the `--show-bin-path`
query included; no run needed a repair round or an EX-9 rerun):

| PR | Arm | Total | Export | Resolution | Swap | First build | Own tests (Swift Testing / XCTest) | Selection run | Rebuild after swap | EX-5 repeats |
|---|---|---|---|---|---|---|---|---|---|---|
| 451 | R00 | 51.4 | 0.3 | 5.2 | 0.3 | 18.2 (2) | 2.6 / 9.9 | 10.4 | 4.6 | – |
| 451 | R01 | 31.4 | – | – | 0.8 (2) | 4.6 | – / 11.1 | – | 4.4 | 10.5 (4) |
| 451 | R10 | 15.5 | – | – | 0.5 | 4.7 | – / 10.3 | – | – | – |
| 451 | R11 | 59.0 | 0.3 | 2.5 | 0.3 | 18.1 (2) | 2.8 / 9.9 | 10.8 | 4.2 | 10.2 (4) |
| 166 | R00 | 22.2 | 0.3 | – | – | 15.7 (2) | 2.8 / 3.3 | – | – | – |
| 166 | R11 | 2.1 | 0.3 | – | – | 1.8 (2, failed) | – | – | – | – |
| 933 | R00 | 36.7 | 0.3 | 0.9 | – | 24.3 (2) | 3.6 / 7.7 | – | – | – |
| 933 | R11 | 46.9 | 0.3 | 0.9 | – | 34.0 (2) | 3.6 / 8.1 | – | – | – |
| 367 | R00 | 18.9 | 0.3 | 0.9 | – | 12.3 (2) | 2.1 / 3.3 | – | – | – |
| 367 | R11 | 18.5 | 0.3 | 0.9 | – | 11.8 (2) | 1.9 / 3.6 | – | – | – |
| 522 | R00 | 13.6 | 0.3 | 0.9 | – | 10.2 (2) | 2.1 / – | – | – | – |
| 522 | R01 | 12.0 | – | – | 0.5 | 3.8 | 1.7 / – | – | – | 6.1 (4) |
| 522 | R11 | 20.5 | 0.3 | 0.9 | – | 9.5 (2) | 2.1 / – | 1.5 | – | 6.1 (4) |

Hybrids that were skipped (166's R01 and R10 are HARNESS-INCOMPATIBLE; 933's and 367's both; 522's
R10) book nothing. Classification took 0.5–1.2 s and findings 1.6–2.9 s per run.

Single observations from these runs, not corpus figures:

- **Plausibility against wall time.** In each run without sleep, the arms plus classification and
  findings come within 1.5 s of the block's total, and the total within 1.5–3.3 s of the driver's
  wall time (`date +%s`, whole seconds); the rest is process start, workspace removal and rendering,
  which E94 leaves out. 933's rerun holds its 9 s sleep inside the total, probably in R11's first
  build (34.0 s against R00's 24.3 s). In the two
  runs that slept inside the timed part the block absorbed the sleep: 451's text run (wall 741 s,
  575 s of sleep) booked 532.6 s to R01's XCTest run against 11.1 s in the JSON run, and the first
  933 run (wall 919 s, 723 s of sleep) gave a total of 915.7 s. In the first 166 run (wall 54 s) the
  26 s sleep began about 26 s in, as the timed part ended, so its total read 27.1 s, against 26.8 s
  for the second run.
- **Multiplier (SM-8, NFR-15's ratio).** 4.89× (451) and 3.93× (522), where at least one hybrid ran a
  selection and EX-5 repeated rows; 2.21× (367) and 1.91× (933), where E92 skipped both hybrids and
  the run is R00 plus R11. "Head build+test" is R11's resolution, first build and own test run in a
  fresh build directory with SwiftPM's shared caches warm from R00 (E94), so it is not a cold-cache
  figure. On this reading 451 and 522 are above the 3× NFR-15 then set and 933 and 367 below it.
- **Where the time goes in 451.** The two first builds are 36.3 s of 162.7 s; each hybrid build cost
  about 0.25× of a first build (4.6 and 4.7 s against 18.2 s), in line with the swap probe's
  0.19–0.41; the three rebuilds after a swap back (EX-6 selection runs and EX-5 repeats) 13.1 s; the
  six XCTest runs (one process per test under `--parallel`, the two selection runs included) about
  10 s each, and the two EX-5 repeat sets 20.7 s. In 522 the hybrid build was 0.37× of R00's
  first build.
- **custom-dump 166 determinism.** The two JSON reports differ only inside `timing`: with it removed
  (`jq -S 'del(.timing)'`) they are byte-identical (`cmp`). `timing` is the last top-level key. R11's
  `build_log` reads `<tmp>/TemporaryDirectory.<tmp>/vfs.yaml`; no R11 cell carries a log.
- **451's header** has "targets read from Package.swift without running it (D19)" and no E86 line;
  "R01 ran 361 test(s) … R11 ran the same selection" and "R10 ran 358 test(s) … R00 ran the same
  selection". The new tests read N1, N1 and N3 ("2 of 3 discriminate"), with the `#fileID` test's
  issues at lines 69 and 72 of `Tests/AsyncAlgorithmsTests/TestDebounce.swift`.
- **933 and 367** say "R01 was skipped …" and "R10 was skipped …", carry no `selection` on any arm and
  no "selection run for" line; 367 has no E86 line. **522** says "R01 ran 2 test(s) … R11 ran the
  same selection" and "R10 was skipped … R00 ran no selection for it".
- **Sleep changed results, not only timings.** The first 933 run, with 723 s of sleep, read 458 held
  and 83 indeterminate instead of 541 held: 82 R11 cells NOT-RUN and one FLAKY(1/3) "showed no
  progress for 120 s while it ran alone", after 65 EX-9 rerun processes. A second 451 text run with
  about 1,500 s of sleep (one thermal-emergency sleep of 1,027 s) booked 1,031.6 s to R00's rebuild
  after the swap back, which failed, so R00's selection cells read INFRA and 449 rows indeterminate;
  the disclosure said so correctly (E92's partner clause). Open items 2 and 3 below. Those reports
  are kept outside the repository with the sleep log, and none of their figures is used above.

## Open defects and gaps

Found in the v2 reruns, not fixed:

1. **A bug fix that corrects wrong assertions in helper methods reads S3** "Regression masked by a
   support change", most-suspicious (numerics 352; design). The cells are genuine (R01 and R10
   FAIL(outside)), but `testCosh<T>` / `testSinh<T>` are the assertion bodies of `testDouble` and
   `testFloat`. D9 makes them support items, so the rows are support-affected rather than
   modified-assertive (where M3 would apply). A rule-table or D9 question, not an engine defect.
   Resolved by E106: a suite's assertion helper that only its own tests call is folded into their
   bodies, so the three rows read Modified-assertive with the `folded-helper` flag
   (`RealRepositoryRegressionTests`' trimmed 352 shape), a failure inside a folded helper reads at the
   assertion (`FoldedHelperSiteTests`), and 352's cells give M3 (`FoldedHelperFindingsTests`, on
   synthetic cells). Rerun on 352 at f9af224 (`docs/m0-measurements.md`,
   "Twenty pull requests of real packages"): `testDouble` and `testFloat` read M3, and `testFloat80` NOT-RUN on arm64. The figures above are the run's, before E106.

Found in the v3 reruns (item 2 is fixed by E95, item 3 by E92):

2. **The activity watchdog counted system sleep as no progress** (933's and 451's sleeping runs,
   medium; fixed by E95). `SupervisedProcess` measured inactivity with `Date()`, so after a sleep longer
   than the 120 s watchdog a test or build process that was frozen with the machine was stopped as
   stalled: NOT-RUN and FLAKY cells, EX-9 reruns, or a failed rebuild that read INFRA. E95 reads every
   supervision deadline (the inactivity timeout, the grace period, the scan interval) from
   `SuspendingClock`, which stops while the machine sleeps, so a sleep no longer changes the rows; the
   timing block stays on `ContinuousClock` and says how long the run slept. Not yet rerun on a
   sleeping machine.
3. **A pure arm whose swap back failed printed "selection run for R10: 358 test(s) (EX-6)"** in its
   provenance (451's second text run, low; fixed by E92). The disclosure line said R00 "ran no selection
   for it and those rows read INFRA in it", and the cells read INFRA; `MatrixRenderer` printed the line
   from the arm's recorded selection, which `runPartnerSelection` keeps when the swap back fails. The
   clause, the provenance line, the Markdown comment and the JSON arm entry now read one
   `SelectionRerun`: such an arm prints "no selection run for R10: R00 did not rebuild with its own test
   tree written back, so its 358 selection test(s) read INFRA (EX-6)" and its JSON entry has no
   `selection`. Not yet rerun on 451.

Recorded in `docs/execution-decisions.md`, not changed:

4. Under the D19 convention fallback, a manifest-excluded non-Swift file under `Sources/<T>` reads
   production and gets an unlinked hunk (swift-system 367's `CMakeLists.txt`). Fixed by E99: such a
   file now reads other, is listed in the IN-6 warning and has no hunk. Rerun on 367: `CMakeLists.txt`
   reads other, the warning names it, and the provenance counts 6 production hunks (was 7).
5. A head that does not build has no finding of its own (custom-dump 166): §7.7 has only B1, for the
   base. The headline, lead and only group cite R01 HARNESS-INCOMPATIBLE; nothing above the arm
   status says the head does not build. Fixed by E100: the headline starts "Head build failed (R11
   build-failed): Package.swift does not build; no change of outcome is counted" with the deciding
   diagnostic under it, leaves out the k line, the lead says "head build failed, no change of outcome
   counted", the rows group by the failed build (rerun on 166: `×107 R11 DNC(target)`,
   `×2 R00 XFAIL · R11 DNC(target)` and one NOT-RUN row), and the JSON (schema 1.4) has
   `headline.head_broken` and `lead.head_broken`. Still no rule of its own.

Gaps for the corpus study:

6. The resolution cutoff defaulted to the run date (v3: 2026-12-02, today's UTC date when it ran).
   EX-10 asks for the PR's merge date in the evaluation corpus; corpus runs must pass
   `--resolution-cutoff`.
7. Timings are single samples on one machine; the corpus study needs runs with the machine kept awake
   (lid open, or the run on a desktop), and should discard or rerun any run whose sleep log overlaps
   it. Since E95 a run that slept for more than a second says so in its own timing block (the
   "asleep … of the total" line, JSON `timing.suspended_seconds`), so such runs can be found from the
   report without the sleep log; their phase figures still include the sleep.

## Plausibility: where the report read right or wrong for the PR

Read right (v1, v2 or v3):

- **Production-only PRs** (algorithms 246, numerics 358, swift-system 367, swift-log 496,
  http-types 150, service-lifecycle 265, argument-parser 933): every row held. In 246, 358 and 367
  the change sits behind `#if` branches a macOS SwiftPM build never compiles, so no test could tell
  the revisions apart; the hunk view led in each.
- **New API** (algorithms 224): the 12 new tests did not compile on old code, read N2 "New API
  covered" (uninformative), and every one linked to the added `EndsWith.swift` hunk.
- **Broken base** (async-algorithms 399): the base hits the very 6.4 region-isolation error the PR
  fixes; every row reads B1 with the hybrids skipped (EX-13).
- **After the fixes**: swift-log 522 (2 N1, matching 5 expectation failures in a manual R01),
  argument-parser 961 (2 N1, 6 N3, 263 support rows held through the hybrids), custom-dump 170
  (5 M3 and a real M4), case-paths 248 (N1), swift-system 412 (M5 with an R01 CRASH, matching a
  manual R01 precondition failure), async-algorithms 451 in v3 (2 N1 and 1 N3, the `#fileID` test
  included, E90).

Read wrong, or weaker than the PR deserved:

- **v1, every PR with a test change**: the hybrid evidence was lost to E86's defect; 687 rows read
  H1. Manual R01 runs showed the lost evidence in 522, 155, 250, 352 and 412.
- **Support over-approximation (CL-2 target scope, D9)**: one file-private type added to one test
  file made every test in the target support-affected: 263 rows in argument-parser 961, 358 in
  async-algorithms 451, 21 in case-paths 248. A file-private type cannot reach another file. After
  the fixes these rows hold through the hybrids, so the cost is hybrid build and run time, not
  indeterminate rows.
- **By-name linkage limits (WL-1)**: production hunks with no linked tests where tests reach the
  changed symbol indirectly (961's `ParsedArgument.init` through `SplitArguments`, 451's
  `upstreamThrew` through `debounce()`, custom-dump's `_customDump` through `customDump`, 248's
  `shouldGenerate`). Over-linking where a bare name matches across platforms: swift-system 367's
  Windows-only `open` hunk links to 29 macOS tests that call `FileDescriptor.open` (CL-6, no module
  filter under the fallback).
- **Config-dependent rows**: rows that read NOT-RUN in both pure arms are Indeterminate by the rules
  but numerous: 36 of 131 rows (28%) in swift-system 412 (Linux and Windows tests), 91 of 452 in
  async-algorithms 451 (a trait off by default), 19 of 89 in numerics.
- **Numerics 352**: S3 most-suspicious for a bug fix (open item 1; resolved by E106, which reads the
  rows Modified-assertive and M3).
- **Async-algorithms 451**: N1i where N1 is right in v2; fixed by E90, v3 reads N1.
- **Custom-dump 166**: nothing above the arm status says the head does not build (open item 5).
- **Minor**: in algorithms 224 every DNC(unit) row points at the emptied file's first error (line
  20), including tests 30 lines further down.

## Limitations

- 10 packages, 2 PRs each, picked by hand rather than drawn with a seed: no share here estimates a
  population figure, and the test-change and discrimination shares are biased upward by the choice.
- One machine (Apple M1, macOS 27.3), one toolchain (Swift 6.4), one run per configuration except
  the custom-dump 166 determinism checks and the v3 runs repeated because the machine slept. Timings come from a warm machine and are single samples.
- Per-arm timings exist only for the five v3 reruns, one sample each, four of them with no sleep
  and one with a 9 s sleep; the incrementality probe measured builds only, without test runs or
  repair.
- 10 of the 20 PRs were rerun after the fixes. The rest (algorithms 224 and 246, numerics 358,
  swift-system 412 except as text, async-algorithms 399, http-types 155 and 150, service-lifecycle
  250 and 265, case-paths 216) keep their v1 reports; 155, 250 and 412 would change under E86.
- The manual R01 checks used the base tree with the head's test files and `swift test --filter`,
  not revid's environment.
- The PRD's M0 corpus work (random-sample arm, splits, keys, SM-13 strata, VA-7 profile on the
  tuning split, VA-8, VA-9) is not started by this run.
