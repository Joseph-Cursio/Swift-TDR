# M0 real-repository run

What `revid pr` did on 20 merged PRs of ten public SwiftPM packages, what that cost, which revid
defects it exposed (fixed as E84–E89 in `docs/execution-decisions.md`, or left open), and what the
M0 probes measured for the **[U]** items of §12 that the §16 M0 row lists.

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
| Command | `revid pr --package-path <clone> --base <first parent> --head <merge commit> --format json`, Tier 2, no `.revid.yml` in any package, profile defaults |
| Resolution | Packages with no `Package.resolved` resolved under EX-10's cutoff, set to the run date (2026-12-01), not the PR's merge date |
| Timing | Wall seconds from the driver script (`date +%s` around the command); `/usr/bin/time` for a few runs. The JSON has no per-arm timings |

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
  Reproduced without revid. Cause category: other (SwiftPM build graph). revid reads them U4.
- swift-case-paths 216: 16 expected-failure tests crash with SIGBUS in both pure arms, inside
  xctest-dynamic-overlay 1.x's `TypeInfo.fullyQualifiedNameComponents` under `_currentTestID()`
  (from the crash reports). An environment issue of the old dependency, not of the PR.

**Test-change share (VA-7's static screen).** 9 of 20 drawn PRs (45%) have a new or modified test
row; 9 of 18 buildable PRs. Exclusions: 2 (compiler or language change), neither with a new or
modified test. swift-numerics 352 changes tests only inside helper methods, which D9 reads as
support, so it is not counted. The selection favoured test-changing PRs, so 45% says nothing about
VA-7's "> 50% of PRs have no test change" threshold.

**What the new and modified tests did (after the fixes).** In the 7 PRs where revid ran the hybrids
on new or modified tests (v2, or v1 where all four arms ran), 33 tests:

| Reading | Tests | Where |
|---|---|---|
| Discriminating: N1, M3, M5 | 12 | N1: 961 (2), 451 (1), 522 (2), 248 (1); M3: 170 (5); M5: 412 (1) |
| Pass on both: N3 | 7 | 961 (6), 451 (1) |
| N2, new API that does not compile on old code | 12 | 224 |
| N1i, fails on old code for an incidental reason | 1 | 451 (a revid defect: should be N1, see open defects) |
| M4, loosened to pass | 1 | 170 |

12 of 33 (36%) discriminate; 13 of 33 once the 451 defect is fixed. The 7 new tests of http-types
155 and service-lifecycle 250 were not measured by revid (v1 gated their hybrids and they were not
rerun); a manual R01 showed 1 of the 6 in 155 failing on old code and the 1 in 250 hanging there.
VA-7 reads this share over bug-fix and behaviour-change PRs only, with PR types labelled blind; no
such labelling was done here.

## Cost

The JSON records no per-arm build or test time, so the cost study (NFR-15: median and p90; NFR-20:
header timing) cannot be read from reports. Every number below is either whole-run wall time or a
separate probe.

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

**NFR-15 (Tier 2 ≤ 3× a cold head build + test).** Not measurable from this run: no cold head
build + test was timed under revid's conditions. As a bound only, revid's Tier 2 wall time over the
probe's cold build-only time was 5.7× (algorithms 224), 7.4× (swift-log 522), 7.6× (argument-parser
961), 10.4× (numerics 352) and 14.1× (custom-dump 170). These ratios overstate the NFR-15 ratio,
because the denominator has no test run and no dependency resolution and the numerator includes two
exports, two resolutions and EX-5 repetitions. The corpus study needs per-arm timings in the report
or a timed baseline next to each run.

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
happened).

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

## Open defects and gaps

Found in the v2 reruns, not fixed:

1. **A `#fileID`-spelled XCTest issue path is not matched to the test file** (async-algorithms 451,
   medium). `test_upstreamFailureWithoutOutstandingDemand` fails on old code inside its own body
   (lines 69–73, "expected failure but got finish at tick 4"), but the issue path reads
   `AsyncAlgorithmsTests/TestDebounce.swift` because the helper takes `file: StaticString = #file`,
   which is `#fileID` in Swift 6 mode. `FailureSiteLocator` requires `location.path == file`, so the
   site reads outside, the row N1i (note) instead of N1 (expected), and the headline discriminating 1
   instead of 2. It is the only issue path across the ten v2 reports not rooted at `Tests/`,
   `Sources/` or `Package`.
2. **Two notions of "static" disagree** (451, medium, latent). `ManifestDigest.isStatic` also
   requires the manifest to avoid `FileManager`, `ProcessInfo` and `Context`; `ManifestReader`
   accepted async-algorithms' manifest, whose only dynamic code is the common
   `if Context.environment["SWIFTCI_USE_LOCAL_DEPS"] == nil { … }`. The header then says both
   "targets read from Package.swift without running it" and "the manifest is not static but is the
   same at both revisions … test-support targets outside Tests/ stay at the production revision",
   while the overlay did swap three `Sources/` support roots. If such a manifest changes, every
   hybrid cell is gated although the targets were read and could be compared.
3. **An empty hybrid selection still gets the EX-2/EX-6 sentence** "R01 ran 0 test(s) … R11 ran the
   same selection, and those rows compare its selection cells" (933, 367, 496, 522's R10; low). In
   367 the E86 line also says the hybrids swap the convention test roots when neither swapped.
4. **A bug fix that corrects wrong assertions in helper methods reads S3** "Regression masked by a
   support change", most-suspicious (numerics 352; design). The cells are genuine (R01 and R10
   FAIL(outside)), but `testCosh<T>` / `testSinh<T>` are the assertion bodies of `testDouble` and
   `testFloat`. D9 makes them support items, so the rows are support-affected rather than
   modified-assertive (where M3 would apply). A rule-table or D9 question, not an engine defect.
5. **The DNC(target) log tail keeps the `$TMPDIR` prefix** (custom-dump 166, low). E89 scrubs the
   `TemporaryDirectory.<suffix>` component only; each of the 110 R11 cells still carries
   `/var/folders/…/T/TemporaryDirectory.<tmp>/…`. Deterministic per machine, not across machines.
   The JSON is 1.08 MB (v1 1.28 MB), about 2.7 KB of it per row from that one cell.

Recorded in `docs/execution-decisions.md`, not changed:

6. Under the D19 convention fallback, a manifest-excluded non-Swift file under `Sources/<T>` reads
   production and gets an unlinked hunk (swift-system 367's `CMakeLists.txt`).
7. A head that does not build has no finding of its own (custom-dump 166): §7.7 has only B1, for the
   base. The headline, lead and only group cite R01 HARNESS-INCOMPATIBLE; nothing above the arm
   status says the head does not build.

Gaps for the corpus study:

8. No per-arm build or test timings in the report (the Arm schema has no timing field), so NFR-15
   and NFR-20 cannot be read from runs.
9. The resolution cutoff defaulted to the run date. EX-10 asks for the PR's merge date in the
   evaluation corpus; corpus runs must pass `--resolution-cutoff`.

## Plausibility: where the report read right or wrong for the PR

Read right (v1 or v2):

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
  manual R01 precondition failure).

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
- **Numerics 352**: S3 most-suspicious for a bug fix (open item 4).
- **Async-algorithms 451**: N1i where N1 is right (open item 1).
- **Custom-dump 166**: nothing above the arm status says the head does not build (open item 7).
- **Minor**: in algorithms 224 every DNC(unit) row points at the emptied file's first error (line
  20), including tests 30 lines further down.

## Limitations

- 10 packages, 2 PRs each, picked by hand rather than drawn with a seed: no share here estimates a
  population figure, and the test-change and discrimination shares are biased upward by the choice.
- One machine (Apple M1, macOS 27.3), one toolchain (Swift 6.4), one run per configuration except
  the custom-dump 166 determinism check. Timings come from a warm machine and are single samples.
- No per-arm timings; the incrementality probe measured builds only, without test runs or repair.
- 10 of the 20 PRs were rerun after the fixes. The rest (algorithms 224 and 246, numerics 358,
  swift-system 412 except as text, async-algorithms 399, http-types 155 and 150, service-lifecycle
  250 and 265, case-paths 216) keep their v1 reports; 155, 250 and 412 would change under E86.
- The manual R01 checks used the base tree with the head's test files and `swift test --filter`,
  not revid's environment.
- The PRD's M0 corpus work (random-sample arm, splits, keys, SM-13 strata, VA-7 profile on the
  tuning split, VA-8, VA-9) is not started by this run.
