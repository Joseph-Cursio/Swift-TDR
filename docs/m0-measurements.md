# M0 measurements

What the M0 probes measured for the **[U]** items of §12 that the §16 M0 row lists, after the
real-repository run (`docs/m0-real-repo-run.md`), in one place: issues #15 to #20, then the first corpus
figures, from the tuning draw tuning-1. Each section
gives the method, the figures, the PRD items it answers and the answer, its caveats, and the
committed probe or script that reproduces it.

Sections #15 to #20 are **not** the M0 corpus. Every figure in them comes from one machine and one toolchain,
on probe packages or on hand-picked PRs of the ten packages of the real-repository run, so none is a
corpus figure for NFR-15, VA-2, VA-7 or SM-13. The tuning-1, NFR-15 and VA-8 sections are the exception: their
figures are corpus figures. The machine was shared with other jobs throughout; each
section gives the load it saw. The earlier run's "Cost" and "M0 [U] measurements from the probes"
sections stay as written; where a figure here supersedes one there, the section says so.

The probe packages and scripts are under `Probes/` and are cited by commit SHA once committed. Raw
logs, work directories and per-run JSON stayed outside the repository, except the timings and per-PR summaries of
the NFR-15 rerun (`Probes/CostStudy/nfr15/rounds/`) and of VA-8 (`Probes/CostStudy/sweep/results/`); the committed
captures are scrubbed of personal paths.

## Setup

| Item | Value |
|---|---|
| Machine | Apple M1, 8 cores, 16 GB, macOS 27.3 (26C5047e), arm64, APFS; shared with other jobs |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1, clang-2100.3.34.1), swift-driver 1.168.6; `xcrun llvm-cov` / `llvm-profdata` from the same Xcode (Apple LLVM 21.0.0) |
| revid | Release build of `30354c6` (`.build/release/revid`, `--version` 0.1.0-dev); no source file was newer than the binary. Four of the Tier 2 reports used as references (522, 367 and 451 in #16 and #17; 933 in #17 only) come from the v3 build of 2026-12-01 (see `docs/m0-real-repo-run.md`, "v3 reruns") |
| Date | 2026-12-02, from about 08:30 (the probe packages) to 13:05 local (the last mutation run), one measurement at a time |
| Statistics | Median as `statistics.median`; p90 by nearest rank (the ⌈0.9 n⌉-th smallest), so with n ≤ 9 the p90 is the maximum (at n = 10 it is the second largest). A figure without n is a single observation |
| Load | `uptime` / the 1-minute load average before and after every timed step, per section. Ranges are 1.5–8 for most steps; builds of swift-syntax pushed the samples to 34 (their own compile jobs, see #16) |

## Summary

| PRD item | Status | Answer | Section |
|---|---|---|---|
| SW-1a known-issue shape | Reproduced from committed probe | A non-intermittent `withKnownIssue` with nothing recorded is one issue with `isFailure: true, isKnown: false` and the text "Known issue was not recorded"; a strict unmatched `XCTExpectFailure` is `<failure message="failure">` plus a console line | #15 (1) |
| WL-1 / §11.2 `stack_frames` for Swift Testing | Reproduced from committed probe | False on 6.4: a thrown error's issue at 6.3 and 6.4 has no backtrace field (0 of 18 issues at 6.4 carry one) | #15 (2) |
| EX-9 / SW-19 symbolicated backtrace from an isolated CRASH rerun | Reproduced from committed probe | Not on stderr as revid runs it (only the `fatalError` line). On stderr with `SWIFT_BACKTRACE=enable=yes,interactive=no`. A symbolicated `.ips` appears 0.8–1.7 s after exit and names the test function by symbol, not by runner ID | #15 (3) |
| §12.6 effective locale and home redirect | Reproduced from committed probe | `Locale.current` ignores `LC_ALL` (en_US under revid); `TZ=UTC` honoured; `NSHomeDirectory()` follows `HOME`; `NSTemporaryDirectory()` and `UserDefaults` do not | #15 (4) |
| §12.6 AppleLocale pin | Measured | The per-arm home's global defaults do nothing. A launch argument works, but only if revid launches the runner itself (`swiftpm-testing-helper` or `xcrun xctest -XCTest`), not through `swift test` | #15 (4) |
| §12.6 fresh-home row: Keychain | Measured | Under the redirect there is no default keychain (-25307). With user interaction off a file-based `SecItemAdd` fails (-25308); with it allowed (splint #32's `CredentialTests`) it blocks until the 120 s watchdog. The redirected `HOME` is the cause, not the stripped environment or the new session. An item already in the login keychain reads -25300 (not found) under the redirect. Since E109 each test process's home has an empty keychain of its own as its default and only search-list entry: splint's tests pass, and its run fell from 1,032 s to 57 s. Checked from inside a test process under `revid pr` (#20): the login item still reads -25300, and a write with interaction allowed succeeds at once and lands only in that keychain; naming the login keychain's path still reaches it (no isolation, NFR-10) | #15 (4), NFR-15, E109, #20 |
| EX-10 fingerprint locale | Fixed (E102) | The header said "AppleLocale not set" while every test process saw en_US | #15 (4) |
| SM-8 / SW-22 / WL-2 coverage cost | Measured (9 PRs, single machine; 12 tuning-1 PRs from 12 other repositories, in the VM, two rounds) | Instrumenting a pure arm in place costs about 2 % of the arm (1.02× on both samples). With SW-23's default per-test runs, Tier 2 ÷ head build+test goes 4.40× → 4.66× in place (median), 6.52× with SW-22's separate instrumented build (4.44× and 6.30× without the per-test runs); on the corpus PRs 2.65× → 3.12× and 4.72× (2.64× and 4.24× without; p90 3.24 → 4.96 and 6.46). There the median PR gains 0.08× in place with per-test runs: the median moves because one PR, ChaosTesting #1, crosses a gap between two groups. In place adds a median 0.03× head build+test, a separate build 1.62×. Instrumented hybrids cost what plain ones cost | #16 |
| SW-23 held-coverage mode (VA-2's price) | Measured (9 PRs; 12 corpus PRs) | 1.57 s per held test per side through `swift test` (p90 3.78), 0.14 s straight from the bundle; on the corpus PRs 1.51 s (p90 4.95) and 0.16 s; opt-in, as SW-23 says | #16 |
| NFR-15 | Measured (tuning-1, plain Tier 2, 27 PRs from 27 repositories, two rounds at fdb89ac) | Tier 2 ÷ a cold head build + test, each PR's mean of two rounds: median 3.18×, p90 5.07× (n = 26); round 1 3.14× and 4.82×, round 2 3.29× and 5.33×. 11 of 26 at or below 3×, 23 at or below 5×. PRs where a hybrid swapped a test tree: median 3.99× (n = 11), none at or below 3×; the rest 2.86× (n = 15). It missed the 3× limit it was measured against, at the median and the p90 in both rounds. The owner raised the limit after this result (2026-12-29) to a median of 4× and a p90 of 6×, which the sample meets. No coverage, which NFR-15's budget includes (#16). The first run (34cc4cd, before E109) read 3.05× and 5.38× (n = 27, one an upper bound) | NFR-15 |
| VA-2 kill criterion | Measured (tuning-1, plain Tier 2) | Not triggered: median 3.18× a cold head build + test (n = 26), 2.35× E94's head build+test (n = 27), against the 5× line. Coverage modes not included (#16) | NFR-15 |
| TK-13 / SW-33 / TQ-4 changed-line mutation cost (§7.11) | Measured (pilot, 10 PRs) | 0.38× a Tier 2 run on the median PR (p90 0.55), 1.66× a head build+test; mostly SwiftMutator's own two build-and-test passes | #17 |
| TQ-7 killing tests | Partly measured | Needs `stopAtFirstFailure: false` (+0.4 to +12 s per run); the name mapping onto ID-1 keys is still **[U]** | #17 |
| SW-20 shrink under the watchdog | Measured (synthetic shapes; 10 real packages, VM) | The shrink is uncapped and silent; alone, it passes 120 s once body cost × candidates does (≤ 50 structs at 14 ms: 2 of 10 runs). Through revid the synthetic red cell read FAIL, UNATTRIBUTED or TIMEOUT. TIMEOUT also came at the default watchdog, in 1 of 3 runs at 04a656e, when the alone rerun's own shrink passed 120 s. On real property tests the observed failures never came close: 105 failures (61 shrank, all with cheap bodies) finished within 3.1 s, shrink included, and no property row read TIMEOUT in 10 `revid pr` runs (4 with a shrinking failure; its 8 TIMEOUT cells were a mutant's endless loop and a slow test at the SHA). No M0 package has a property test | #18 |
| SW-20 on a real package | Measured (swift-homomorphic-encryption #291) | The 120 s default stops six passing tests per pure arm (218–8,081 s each in debug). Under swiftbuild revid's watchdog saw no Swift Testing progress until `swift test` exits, so it bounded whole test targets: fixed by E110 (UNATTRIBUTED 32/34 → 18/13, tests run alone 60/53 → 32/35, `revid pr` 6,106 → 6,722 s). The 18/13 UNATTRIBUTED left likely came from tests of helpers started after the watchdog fired (reproduced on a probe package; on #291 inferred): fixed by E111 (UNATTRIBUTED 18/13 → 0/0, tests run alone 32/35 → 6/5, `revid pr` 6,722 → 5,331 s) | SW-20's watchdog on a real package |
| §16 M0 crash-rerun cost (EX-9, SW-19) | Measured (13 packages: 2 on the host, 11 tuning-1 in the VM) | At 30354c6 a trap that left ≥ 100 tests pending cost the full 100-rerun budget, 137–179 s per run, EX-9's acceptance failed past 100 pending and CR1 misfired; fixed by E101. With E101 the count follows the tests running at the crash, not the pending ones: a late trap costs 2 rerun processes in R11 (1 on swift-semantic-string, whose R01 is gated; 11 packages: 4.7–14.0 s, 0.16–0.52× head build+test), a trap at the start 2–12 (10.0–73.2 s, 0.41–3.17×; host 4–10, 6.7–16.2 s); a process costs one `swift test` invocation (host 1.3–1.9 s, VM median 6.38 s of per-arm averages); every trap CRASH and N4, nothing UNATTRIBUTED, no CR1 | #19 |
| NFR-19 peak extra disk | Measured (10 repositories); met under NFR-19's 5 % tolerance | On a first run with empty SwiftPM caches (5 tuning-1 PRs, VM, references at revid's path length) the peak exceeds two trees plus their `.build` by 0.2–0.3 % on four PRs, hybrids or not, and 2.2 % on one whose hybrid swaps grow both workspaces (single sampled peaks; one repeat moved 1.6 %); the shared caches grow by what a plain cold build adds (64–384 MiB); counted by blocks, run directory and caches together peak at 0.87–0.98× of the budget. With a warm cache (5 earlier PRs, references at an unrecorded path length, error unknown) within 2 % | #20 |
| SW-26 / OQ-11 Linux stream | Measured (the probe package, Swift 6.4.4, Ubuntu 24.04 arm64 in a container) | Swift Testing's event stream is the same as on macOS: apart from times and backtraces (shorter on Linux, only in the versions revid does not read), the records at every version differ only in the run header, and revid reads the same outcomes, locations and messages. XCTest's console is not: revid read every Linux XCTest failure, error and crash as FAIL(outside) with the message "failure", until E112 gave it a reader for Linux. A nested `XCTestCase` class stops the whole test build, and a failure in `class func setUp` is lost | Linux stream |
| SW-26 `revid pr` on real packages | Measured (20 hand-picked PRs of ten packages, Swift 6.4.4 on both platforms, VMs) | 3,626 of 3,823 rows have the same four cells on Linux as on macOS (3,428 with a result). Of the rest, 189 are tests one platform does not compile, 5 are assertions a package's library cannot record on Linux, and 3 are compile errors some builds do not report. The 13 assertion failures common to both have the same locations. Two Linux rounds gave the same cells | Linux stream |
| SW-26 `revid pr` on corpus PRs | Measured (tuning-1: 78 PRs of 32 repositories that build on macOS, Swift 6.4.4 on both platforms, VMs) | 40 build on Linux at base and head, 36 at neither, 2 at the head only; 33 of those 38 stop at an Apple-only module or API, and none was traced to revid. In those 40, 5,088 of 5,198 rows (97.9%) have the same four cells. 82 are tests a source `#if` leaves out on Linux, 15 a race between one package's tests, 13 other causes in the packages, Foundation, `libdispatch` or the compiler's log. No misreading was found on Linux only, but two that do not depend on the platform drop results: a test target with a hyphen in its name (seen on macOS; its package does not build on Linux), and XCTest twins under `#if`/`#else` (seen on both). Multiplier: median 2.49× on macOS, 2.58× on Linux | Linux stream |
| NFR-10 macOS isolation mechanism | Measured (one Mac, a planted fixture) | A throwaway macOS VM per run with no network connected: a test in it reached none of the Mac's files, processes or network, and `revid pr` ran there. Starting and removing the VM takes a median 27 s (n = 5, prepared golden VM), and the first run in it about 48 s longer than a second. Tart's default network reaches the Mac and the internet, and its default gives the VM the Mac's clipboard. Dependencies without a network, and keeping tests away from revid itself (NFR-11), are open | macOS isolation |
| VA-8 per-commit cost (CM-18, NFR-18) | Measured (tuning-1, 33 PRs from 20 repositories, a reconstructed sweep; curation not labelled) | The sweep costs a median 1.13× the PR-level Tier 2 run (p90 2.15×, range 0.85–9.32×), above VA-8's illustrative 2× on 5 of 33. It grows with the commits: 1.02× at 2, 1.18× at 3, 1.64× at 4–6 (n = 8), 2.04× and 4.13× on the two longer ones. Whichever of these PRs are curated, any 11 or more of them have a median at or below 2× | VA-8 |
| VA-8 history profile | Partly measured (tuning-1, 134 PRs) | 50 of 134 PRs have ≥ 2 buildable commits after folding (37.3 %; Wilson 29.6–45.7 %), at most 69 (51.5 %) if the 19 with both landed sides broken were buildable. The curated share needs labellers | VA-8 |
| VA-9 randomised-row counts | Partly measured (tuning-1, 134 PRs) | (a) 0 of 134 PRs change a randomised row (Wilson ≤ 2.8 %; 0 of 56 repositories, ≤ 6.4 %); (d) 0 add a property-test library; none of the 56 screened packages has a randomised row; (e) 0 of 56 repositories have a fuzz target (Wilson ≤ 6.4 %). (b), (c) need the matrix | tuning-1 |
| §16 M0 buildability by cause | Measured (tuning-1, 134 PRs, 56 repositories) | 98 of 134 buildable per EX-10 (73.1 %; Wilson 65.1–79.9 %); 104 build on both sides, 6 of them only with unbounded pins. Of the 36 excluded: platform 22, other 7, cutoff failed 6 (all built unbounded), compiler or language 3, dependency resolution 1 (by either side; build.json, built before the classifier fix, records 3 of the other, a failed first resolve, as cutoff failed) | tuning-1 |
| EX-10 date-bounded resolution | Measured (tuning-1) | Worked on 24 of the 36 sides where it rewrote pins (67 %); on 12 SwiftPM refused the cutoff pins and the build resolved unbounded | tuning-1 |
| SW-9 gated hybrids (VA-1, SM-5) | Measured (tuning-1) | Every hybrid cell gated in 22 of 134 drawn PRs (16.4 %; Wilson 11.1–23.6 %): 14 inherited-field diffs, 8 manifests that cannot be compared; some cell gated in 23. They hold 36 % of non-unchanged rows | tuning-1 |
| SW-28 SwiftLint SARIF reporter (§16 M0) | Measured (SwiftLint 0.65.1) | It has one, with the same violations as JSON but no `partialFingerprints`, no end of range, and a path that is wrong in macOS's temporary folders. Read JSON. Neither reporter keeps one order across runs, so the adapter must sort | SwiftLint's SARIF reporter |
| VA-1 kill criterion (SM-5) | Measured (tuning-1; 35 PRs run on macOS, 9 on Linux, the rest from macOS records) | Not triggered on the sample: the median Indeterminate share is 4–7.2 % over the 46 buildable PRs with a non-unchanged row, 10–11.7 % over the 50 that build on both sides and 21.4 % over all 55 drawn, against 50 %. 15 of the 46 are above 50 %, 13 at 100 % | tuning-1 |
| VA-3 firing-rate upper bounds | Estimated (tuning-1, static) | Per-PR bounds: X family 6.0 % (≤ 11.3 %; at least 180–340 drawn PRs for 20 firing PRs), X5 0.7 % (one PR; at least 500–2,700), M 11–13 %, S 20.1 %, N 23.9 %, U 61.2 % | tuning-1 |
| VA-7 test-change share | Measured (tuning-1, static half) | 92 of 134 drawn PRs (68.7 %; Wilson 60.4–75.9 %) have no test change; among PRs with a test target 56.3 % (46.3–65.7 %); among those that also change package source 26 of 64, 40.6 % (29.5–52.9 %). Reported only: the 50 % threshold it exceeded was dropped on 2026-12-26, after this result. The discrimination share and the SM-13 strata are not measured | tuning-1 |
| Changed-line coverage (VA-7, WL-5, SM-13) | Measured (tuning-1, macOS) | Median PR 81.2 % over 40 measured PRs (quartiles 38.3 and 97.0 %; 95 % limits on the median 48.9–92.6 %); pooled 49.5 %, 74.1 % without HTMLKit. 27 of the 79 PRs that change production code have no test target or do not build | tuning-1 |
| Corpus items still open (enriched arm, SM-13 strata, discrimination share, mutation on the tuning subsample) | Still open | The random-sample arm's tuning draw is built (tuning-1); its judgement keys are not filled in, and the enriched arm is not started | Still not measured |

## #15: the committed probe package (SW-1a, WL-1, EX-9, §12.6)

§16 M0 asks for the probe package to be committed. The earlier probes ran outside the repository
(`docs/m0-real-repo-run.md`, "M0 [U] measurements from the probes"). Their four findings are now
reproduced by three probe packages, each with a README, a `run.sh` and scrubbed captures in
`Captures/swift-6.4/`:

| Probe | What it reproduces | Command |
|---|---|---|
| `Probes/StreamProbe` (extended) | SW-1a, `stack_frames`, the trap in a Swift Testing process | `cd Probes/StreamProbe && ./run.sh` (keep its default work directory; the reading tests expect it) |
| `Probes/CrashProbe` (new) | What an isolated CRASH rerun leaves behind | `CRASH_PROBE_WORK=<scratch>/crashwork Probes/CrashProbe/run.sh` |
| `Probes/EnvProbe` (new) | Locale, time zone, home, temp directory, `UserDefaults`, Keychain, AppleLocale routes, the fingerprint | `ENV_PROBE_WORK=<scratch>/envwork Probes/EnvProbe/run.sh` |

Captures are scrubbed before they are written: the account's home reads `<home>`, the work
directory `<work>`, `/var/folders/…/` `<darwin-user-dir>/`, the host `<host>` and the account
`<user>`. xctest prints its whole environment when it rejects an argument; EnvProbe keeps only the
variables revid sets from that dump, because the account's `PATH` lists what is installed under its
home. The scripts fail if a `/Users/` path, the account name or a home-based search-path entry is
left. Load during the runs: 2.1–3.9 (StreamProbe 2.9–3.5, CrashProbe 2.11 → 2.88, EnvProbe 2.48 →
2.05 for the committed run).

**1. SW-1a known-issue shape.** Already in StreamProbe's captures, and reproduced by the rerun
(`StreamProbeOutcomeTests` stays green). `knownIssueNotRecorded()` gives one `issueRecorded` with
`isFailure: true, isKnown: false` and the message "Known issue was not recorded". A recorded known
issue reads `isFailure: false, isKnown: true`. The XCTest side, a strict unmatched
`XCTExpectFailure`, is `<failure message="failure">` in `xctest-parallel.xml` and a console line.
The earlier run's description stands.

**2. `stack_frames` for Swift Testing (WL-1, §11.2): false on 6.4.** WL-1 reads a stack only for
ERROR and CRASH cells, so the evidence is the thrown error. `stack-frames.txt` (second part)
summarises it, n=1 per version:

| Stream | `throwsError()` issue keys (an uncaught throw, ERROR) | `issueRecorded` events with a backtrace key |
|---|---|---|
| `stream-0` (record version `0`) | `_backtrace`, `_error`, `isKnown`, `sourceLocation` | 16 of 17 |
| `stream-6.3` | `isFailure`, `isKnown`, `severity`, `sourceLocation` | 0 of 18 |
| `stream-6.4` | `isFailure`, `isKnown`, `severity`, `sourceLocation` | 0 of 18 |

- Versions 0, 1, 6.2 and experimental 99 carry the underscored `_backtrace`: 27 bare `{address}`
  entries with no image list, which SW-2 does not read. `versions.txt`: `--event-stream-version`
  refuses 6.5 and 99 as experimental; `--experimental-event-stream-version` accepts 99 and rejects 6.5.
- Context for SW-5 and NO-3, not WL-1 evidence: `failsInHelper()`, a `#expect` inside a helper, is
  located at the helper's line 134 at every version (`helper-1`, `helper-6.2`, `helper-99` beside
  `stream-0/6.3/6.4`), never at the call on line 140.

**3. What an isolated CRASH rerun leaves behind (EX-9, SW-19).** CrashProbe traps two production
frames down (`Ledger.post` → `Ledger.validated` → `fatalError`). Each channel's trapping test runs
alone, as revid's rerun does (Swift Testing with the 6.4 stream and `--filter` on the runner ID;
XCTest with `--parallel` and xUnit), directly and under revid's test environment, each without and
with `SWIFT_BACKTRACE=enable=yes,interactive=no`: eight cases. The committed captures and the figures
below are one run of the eight (n=8). The probe was run twice, but its script recreated the work
directory and the first run's log was lost, so the earlier draft's pooled n=16 figures are
withdrawn; `run.sh` now keeps the previous run's log. The `.ips` files themselves were not kept
either, so their facts survive only in the committed summaries.

- **stderr as revid runs it:** only `CrashLib/Ledger.swift:12: Fatal error: negative amount -1`, and
  SwiftPM's "exited with unexpected signal code 5". The stream has `testStarted` and no `testEnded`;
  xUnit has `<failure message="failure">`. No frame on either channel (8 of 8 exit 1).
- **With `SWIFT_BACKTRACE`:** the test process prints a symbolicated backtrace on both channels and
  in both environments, with both production frames and the test frame at file:line:column. `swift`
  and SwiftPM add 4 lines (direct) or 8 (revid's environment) saying backtrace-on-crash is not
  supported for privileged executables.
- **Crash reports:** one `.ips` per case (8 of 8), in the account's own DiagnosticReports despite the
  home redirect, 0.8–1.7 s after `swift test` exits (median 0.9 s, p90 = max 1.7 s, n=8): outside the
  timed rerun, and revid does not wait for it. The cases ran one crash at a time, seconds apart, so
  this says nothing about bursts: the earlier run saw 10 reports for 32 crashing processes on a real
  package, so EX-9 cannot rely on one report per crash. The earlier run's "about 2 s later" was on
  swift-log; 0.8–1.7 s is the trivial probe's.
- **What a report names:** the crashed thread is fully symbolicated (both production frames and the
  test frame at file:line). It carries no display name, runner ID, `swift test` arguments or
  `fatalError` message, but it names the test function by symbol and file:line
  (`CrashProbes.traps()`, `XCTestCrashProbes.testTraps()`). That symbol plus the time window could
  map a report to a runner ID.
- **Wall time of one isolated rerun on this trivial package** (`swift test --skip-build`, load 2–3):
  median 1.17 s, p90 = max 1.51 s (n=8, four conditions pooled). The case revid runs (its
  environment, no `SWIFT_BACKTRACE`) took 1.18 s (Swift Testing) and 1.30 s (XCTest), one
  observation each; revid's environment was slower than direct in all four pairs. SW-19's [V] figure
  is 0.8 s; real-package rerun cost is #19.

**4. Effective locale, home redirect, Keychain and AppleLocale (§12.6, EX-10; #20's §12.6 half).**
EnvProbe's two tests (one per channel) each write a report of what their process sees. revid's
environment is reproduced from `SwiftDeterminismControls.testEnvironment` with `env -i` (as it was then,
with `LC_ALL=en_US_POSIX`; `C` since E105), and the
probe also runs through the real `revid pr` on a two-commit repository (8 test processes over R00,
R01, R10 and R11, all identical). 16 per-process reports in all; every other case is n=1.

| Value | Direct | Under revid (environment and `revid pr`) |
|---|---|---|
| `Locale.current` | en_US ("1,234.5") | en_US: does not follow `LC_ALL` |
| `TimeZone.current` | America/Chicago | GMT (`TZ=UTC` honoured) |
| `NSHomeDirectory()` | the account's home | the fresh home (follows `HOME`) |
| `NSTemporaryDirectory()` | `<darwin-user-dir>/T/` | the same: does not follow `TMPDIR` (E15) |
| `UserDefaults(suiteName:)` plist | the account's `~/Library/Preferences` | the same |
| `SecKeychainCopyDefault` | 0, `login.keychain-db` | -25307; the search list is only the System keychain |
| `SecItemAdd`, file-based keychain (interaction off) | 0; lands in `login.keychain-db`; deleted | -25308 "User interaction is not allowed" |
| `SecItemAdd`, data-protection keychain | -34018 (missing entitlement) | -34018 |

- **Keychain.** Each report adds a dummy generic password with a fresh UUID name, looks it up,
  deletes it and checks it is gone (16 of 16 clean, and no preferences plist left). Keychain user
  interaction is turned off first, so no call can raise a dialog. Answered for §12.6's fresh-home
  row: with interaction off, writes under the redirect fail and do not reach the login keychain.
  The two cases left **[U]** here were measured later in the Tart VM (`Probes/EnvProbe/Keychain/`):
  an item already in the login keychain reads -25300 (not found) under the redirect, and with
  interaction allowed a file-based `SecItemAdd` blocks until the watchdog (splint #32 in the NFR-15
  study). Since E109 each fresh home has a keychain of its own. Under E109's actual setup, from inside a
  test process that `revid pr` ran (`round3.sh`, R00 and R11, 2026-12-10): the default and the only
  search-list entry are the arm's own keychain, the login item reads -25300, and a `SecItemAdd` with
  interaction allowed returns 0 at once and lands in that keychain, never in the login keychain. A test
  that names the login keychain's path still reads the item, so this is not NFR-10's macOS isolation
  mechanism (measured since, see "macOS isolation").
- **AppleLocale** (`routes.txt`, n=1 each, under revid's environment). In the redirected home's
  `.GlobalPreferences.plist` it changes nothing: `Locale.current` and `defaults read -g` stay en_US,
  because cfprefsd reads the account's preferences. `swift test … -- -AppleLocale en_US_POSIX` is
  rejected (exit 64). `swiftpm-testing-helper` run directly, with SwiftPM's `DYLD_FRAMEWORK_PATH` /
  `DYLD_LIBRARY_PATH` and `-AppleLocale en_US_POSIX` appended after `--testing-library
  swift-testing`, gives en_US_POSIX with the event stream and `--filter` working; placed before
  `--test-bundle-path` it runs no test and exits 0; without the DYLD paths the helper traps. `xcrun
  xctest -XCTest <Class/test> -AppleLocale en_US_POSIX <bundle>` gives en_US_POSIX on XCTest, and
  `-XCTest All` on a Swift Testing bundle runs its Swift Testing tests with it; without `-XCTest`
  the argument is rejected. Pinning AppleLocale therefore means revid launches the runner itself,
  on SwiftPM's undocumented helper arguments at 6.4.
- **Defect at 227c27c, fixed by E102: the fingerprint misreported the locale (EX-10).** The `revid pr`
  header said "AppleLocale not set (Foundation's Locale.current follows the system languages)", but
  every test process saw en_US. `SwiftArmRunner.fingerprint()` ran `defaults read -g AppleLocale` with
  `HOME` at `<arm>/probe/home`, which nothing created, so `defaults` exited 1 (`defaults.txt`). Creating
  that directory was not the fix: `defaults read -g` would then report en_US, but that is the global-domain
  variable, not the effective `Locale.current`, which also follows AppleLanguages and, on the helper
  routes, the argument domain. §12.6 and EX-10 ask for the effective locale, so the fingerprint
  should record the `Locale.current` of a small probe launched exactly as the test runner is. E102
  does that; the pre-fix capture (`defaults.txt`) is at commit 227c27c, and the captures now show the
  fixed header (`fingerprint.txt`).

Caveats: single observations except where n is given; the AppleLocale helper route depends on
undocumented SwiftPM internals; the CrashProbe runs added crash reports to the account's
DiagnosticReports (one per crashing process), which were later gone.

## #16: coverage cost (SM-8, SW-22, SW-23, WL-2, VA-2)

Probe: `Probes/CostStudy/coverage/`; tables: `Probes/CostStudy/results/coverage.md`. Nine PRs of
the real-repository run: swift-log 522, http-types 155, swift-system 367, numerics 352, custom-dump
170, service-lifecycle 250, argument-parser 961, async-algorithms 451 and case-paths 248. Trees were
exported with `git archive`; every build and test copies revid's flags and test environment, and
the instrumented builds add `--enable-code-coverage`. Each PR ran twice, plain first in one round and
instrumented first in the other.

```bash
Probes/CostStudy/coverage/run-all.sh <realrepo>/repos <realrepo> <scratch>/round1 1 all
Probes/CostStudy/coverage/run-all.sh <realrepo>/repos <realrepo> <scratch>/round2 2 all
Probes/CostStudy/coverage/tier2.sh .build/release/revid <realrepo>/repos <scratch>/tier2 "<pkg> <PR> <base> <head>" ...
python3 -I Probes/CostStudy/coverage/summarize.py <realrepo> --tier2 <scratch>/tier2 <scratch>/round1/timings.tsv <scratch>/round2/timings.tsv
```

**Load.** The 1-minute load average sampled at step boundaries had a median of 4.1 (round 1) and
8.3 (round 2), max 34.1. The steps ran one at a time, but the samples include the probe's own
parallel compile jobs: builds raised the load on average (+1.3 for arm builds, +2.9 for the hybrids'
production builds; case-paths' cold builds by 4.7–16.8), test steps by little (at most +2.3), merge
steps never. Background load at idle points was about 1.7–2.6. Absolute seconds may be
inflated; the plain/instrumented ratios, taken minutes apart in alternating order, less so.

| Figure | Median | p90 | n |
|---|---|---|---|
| Instrumented cold build ÷ plain | 1.01× | 1.03× | 18 (9 PRs × 2) |
| Instrumented channel runs ÷ plain | 1.02× | 1.10× | 18 |
| Merge + export of the whole package (s) | 0.08 | 0.97 | 18 |
| Pure arm build + test + merge + export ÷ plain | 1.02× | 1.05× | 18 |
| Instrumented hybrid build ÷ plain (in-place design) | 0.99× | 1.02× | 12 (6 PRs × 2) |
| Hybrid build + selection run + merge + export ÷ plain | 1.01× | 1.06× | 12 |
| Plain hybrid build ÷ its revision's cold build | 0.27× | 0.45× | 12 |
| Held test: `swift test` single-test run + merge + changed-file lcov export (s) | 1.57 | 3.78 | 108 runs of 54 tests |
| of which merge + export (s) | 0.04 | 0.21 | 108 runs |
| Held test run straight from its bundle (s) | 0.14 | 0.15 | 91 runs |

- **Two designs for SW-22.** SW-22 asks for a separate instrumented build. Priced that way (one more
  cold instrumented build + test per side), coverage moves the SM-8 median from 4.40× to 6.52×, past
  VA-2's 5× line. Instrumenting the pure arms themselves gives 4.66× (both with SW-23's default per-test runs; 6.30× and 4.44× without them); that needs SW-22 changed, and
  is a recommendation, not a measurement of the PRD's design.
- **Instrumented hybrids (WL-2)** were measured on top of an instrumented production build, which
  exists only in the in-place design. There they cost what plain ones cost: the added seconds ran
  from -0.20 to 1.87 (median 0.03, n=12), noise. Under separate builds an instrumented hybrid would
  also need its own instrumented cold build of the production revision; not priced.
- **SwiftPM's own coverage path** (`swift test --enable-code-coverage`) cannot be compared from this
  run: it always ran second, after the `LLVM_PROFILE_FILE` run of the same tests in the same
  workspace, and was faster in 16 of 18 observations although it also merges and exports. The
  earlier draft's "no dearer" is withdrawn as order-confounded.
- **Held mode is priced by `swift test`'s per-invocation overhead, not by coverage.** That overhead
  was measured under revid's fresh-HOME policy, which points SwiftPM's per-user caches (the manifest
  cache among them) at an empty directory on every invocation; the per-test cost rises with the
  dependency graph (swift-log 1.21 s, service-lifecycle 2.18 s). A shared cache for the `swift test`
  driver was not timed, so direct bundle runs are one lever, not shown to be the only one. Case-paths'
  3.86 s ran at a mean load of 16.9 against 3.7–8.5 for the others and is confounded. The earlier
  draft's "`swift test -v` shows the manifest recompiled" has no saved log and is withdrawn.

**SM-8: Tier 2 ÷ head build+test** (E94's block; 6 fresh runs at `30354c6`, 3 v3 reports from the
lid-closed run of 2026-12-01 with no sleep inside them). One Tier 2 run per PR; the coverage terms
are assembled from the measurements above, since no revid build with coverage exists.

| Configuration | Median / p90, n=9 | Median / p90 without 250, n=8 |
|---|---|---|
| No coverage | 4.40 / 21.59 | 4.16 / 8.09 |
| + pure arms instrumented in place, + SW-23's default per-test runs | 4.66 / 21.81 | 4.66 / 9.41 |
| + a separate cold instrumented build per side (SW-22 as written), + per-test | 6.52 / 23.36 | 6.42 / 11.19 |
| + instrumented hybrids (in place; negative deltas counted as 0) | 4.66 / 21.81 | 4.66 / 9.42 |
| + held mode, R11 only | 17.80 / 31.17 | 14.32 / 31.17 |
| + held mode, both pure sides | 26.18 / 56.47 | 22.15 / 56.47 |
| + held mode, R11, run from the bundles | 5.73 / 22.32 | 5.42 / 10.33 |

- The p90 over n=9 is service-lifecycle 250's single run: 564 s, of which 497 s was R01, where a new
  test that hangs on old code hit the 120 s watchdog four times. Hence the second column. Per PR,
  without coverage: 522 3.93×, 155 3.42×, 367 2.21×, 352 4.40×, 170 8.09×, 250 21.59×, 961 5.12×,
  451 4.89×, 248 3.36×.
- **SW-23's default per-test coverage** (flagged ∪ new/modified rows that ran, both sides, an upper
  bound) adds 0–1.31× head build+test, 0–0.66× per side, over 0–8 rows that ran; rows NOT-RUN in both
  pure arms are left out (15 of 15 for 367, 19 of 21 for 352, 91 of 94 for 451). The earlier draft's
  "0.04–2.0×, 2–94 rows" is withdrawn.
- **Held mode alone, one side,** for these PRs: 54 s (155, 44 held) to 862 s (961, 541 held), 3.8–25.3×
  E94's head build+test (median 7.27, p90 = max 25.30, n=9). SW-23's "about 1 s or more per test"
  holds for `swift test`: 2,000 tests would take about 52 min, about 6 min from the bundles.

**Answers.**
- **SM-8:** without coverage 4.40× (median, n=9); with pure-arm coverage plus SW-23's default per-test runs
  4.66× in place or 6.52× as SW-22 is written (4.44× and 6.30× without the per-test runs); instrumented hybrids as their own figure: noise (+0.03 s median per hybrid); held
  mode apart: 17.80× (R11) and 26.18× (both sides).
- **VA-2:** on this sample the plain Tier 2 median (4.40×) already sits near the 5× line, and SW-22's
  separate build crosses it (6.52×). Held mode stays opt-in, as SW-23 and VA-2 say; its published
  price is 1.57 s per held test per side through `swift test` (p90 3.78).
- **WL-2:** price is no reason to restrict WL-2 to pure-arm coverage, under in-place instrumentation.
- **NFR-15:** not measured here. E94's head build+test is not a plain cold build + test: it adds
  resolution and revid's own test runs (on tuning-1, the NFR-15 section below finds E94's head build+test
  a median 1.19× and 1.26× a plain cold build + test in its rerun's two rounds, above it in 23 and 24 of 26 PRs).
  NFR-15 covers PRs touching ≤ 20 tests: counting new, modified, dropped and silenced rows, all nine
  are in scope (plain median 4.40×); counting support-affected rows too, six are (median 4.16×; 961,
  451 and 248 are out). 9 repositories, one run each, not the ≥ 10-repository study. The study is the
  NFR-15 section below.

Fixed in the committed script: `summarize.py` counted modified rows by the class names `new` and
`modified`, but reports spell them `modified-assertive` / `modified-input`; no figure changed (no
neutral modified row in this sample). Single observations: every Tier 2 figure; n=2 per PR elsewhere.

### On corpus PRs (tuning-1, in the VM)

M0 asks for SM-8's figures on at least 10 SwiftPM repositories. Twelve tuning-1 PRs, one per repository and none of
the nine above, were chosen by a fixed rule (`corpus-select.py`: both landed sides build, a test target, at least one
row, ranked by a hash of the draw's seed and the PR) and run in the Tart VM revid-corpus, since they are third-party
code. Tables: `Probes/CostStudy/results/coverage-corpus.md`.

```bash
python3 -I Probes/CostStudy/coverage/corpus-select.py tuning-1 > Probes/CostStudy/coverage/corpus-tuning-1.tsv
Probes/EnvProbe/Keychain/vm.sh <stage> guest.sh <revid commit> sample.tsv   # <stage>/in as the probe's README says
python3 -I Probes/CostStudy/coverage/summarize.py --corpus <stage>/out Probes/CostStudy/coverage/corpus-tuning-1.tsv
```

Each PR ran two rounds: a fresh Tier 2 run at `85b9932` (EX-10's cutoff from corpus build, `docs/corpus/revid.yml`),
then the head tree's pure arm plain and instrumented in alternating order, 6 held tests, and R01's hybrid where the
report's R01 ran a selection. Tier 2 and head build+test are each PR's mean over the two rounds. Unlike the nine
above, every step ran under a watchdog (3,600 s in all; test and held runs also stopped after 120 s with no change to
their output or to a Swift Testing stream file) and revid's current test environment (E105, E109), on a 6-CPU VM (load
median 2.40, max 9.60). The first run's watchdog did not read the stream files, which cut homomorphic-encryption #196's
Swift Testing runs short; that PR was run again with the fix, and no other PR had a test step near the limit.

| Configuration | Median / p90, n=12 | Without homomorphic-encryption #196, n=11 |
|---|---|---|
| No coverage | 2.65 / 3.24 | 2.31 / 3.08 |
| + pure arms instrumented in place | 2.64 / 3.35 | 2.30 / 3.12 |
| + a separate cold instrumented build per side (SW-22 as written) | 4.24 / 5.15 | 3.92 / 4.93 |
| + pure arms in place, + SW-23's default per-test runs | 3.12 / 4.96 | 3.11 / 3.60 |
| + separate build, + per-test | 4.72 / 6.46 | 4.63 / 5.20 |
| + instrumented hybrids (in place) | 3.13 / 4.96 | 3.12 / 3.61 |
| + held mode, R11 only | 6.42 / 16.67 | 5.96 / 16.67 |
| + held mode, both pure sides | 10.01 / 30.20 | 8.80 / 30.20 |
| + held mode, R11, run from the bundles | 3.78 / 7.59 | 3.37 / 5.27 |

- **The same answers as the nine PRs.** Instrumenting a pure arm costs 1.02× (p90 1.05, n = 12 PRs); in head
  build+test units in place adds a median 0.03× (−0.03 to 0.11) and SW-22's separate build 1.62× (1.51 to 1.95).
  Instrumented hybrids add a median 0.20 s (−0.28 to 2.64 s, n = 8 on 4 PRs). Held mode costs 1.51 s per held test
  per side through `swift test` (p90 4.95, n = 142 runs), 0.16 s from the bundle.
- **Lower multipliers than the nine** (2.65× against 4.40×), on a different machine, environment and sample; the
  probe's plain head build+test has a median of 16 s here against 20 s there. The PRs fall in two groups: six with no hybrid run at
  2.11–2.31×, five with hybrid runs at 2.99–3.24×. The n = 12 median lies between them (the mean of 2.31 and 2.99),
  so it moves with one PR: in place with per-test runs reads 3.12× because ChaosTesting #1 crosses to the upper
  group, while the median PR gains 0.08× (without ChaosTesting's per-test term the median would read about 2.7×).
- **SW-23's per-test term** is zero on 7 of the 12 (no flagged, new or modified row that ran). ChaosTesting #1's 21
  rows (17 new, 2 modified, 2 support-affected) add 2.84× its 16.3 s head build+test counted on both sides; a new row
  reads R11 only, so about 1.69× is the tighter figure. Per-test runs lift the p90 from 3.35× to 4.96×: FloconSwift
  #7's 0.62× alone would take it to 3.60×, ChaosTesting's to 4.96×.
- **homomorphic-encryption #196** (11.41× without coverage) is SW-20's case: revid's Swift Testing step ends with
  TIMEOUT cells after 202–207 s, then 940–1,185 s of EX-9 reruns per pure arm; its second round also ran four EX-5
  repeats per pure arm (Tier 2 2,439 s and 3,685 s). The probe's channel runs stop the same way, after 120 s with no
  change at about 198 s, so its (a) test seconds are the time to that stop.
- **SwiftPM's coverage path** for a held test was dearer only on the two largest packages: HTMLKit 13.9 s against
  7.2 s, homomorphic-encryption 15.2 s against 4.5 s per test. It always ran second; its cause was not isolated.
- **Held picks.** `held.sh` now sorts `swift test list`'s output before it picks; on the first run's script the picks
  followed its order, which differed between rounds in HTMLKit #222 alone (two samples of its tests, not one).

**Answers on ≥ 10 repositories** (12 here, 21 with the nine above):
- **SM-8:** without coverage 2.65× (p90 3.24); with pure-arm coverage and SW-23's default per-test runs 3.12× in
  place (p90 4.96), 4.72× with SW-22's separate build (p90 6.46); instrumented hybrids +0.01×; held mode apart: 6.42×
  (R11) and 10.01× (both sides), 3.78× with bundle runs.
- **VA-2:** not triggered by coverage. Every median but held mode's stays below 5×; SW-22's separate build takes the
  p90 past it (6.46×, 5.15× without per-test runs); in place it stays under (4.96×). In-place instrumentation needs
  SW-22 changed, which is the PRD's decision.
- **WL-2:** as with the nine, price is no reason to restrict it.
- **NFR-15:** E94's head build+test is not NFR-15's cold reference, and these 12 PRs were not drawn as NFR-15's were.
  As a share of head build+test, in-place coverage adds a median 0.03× (0.08× with per-test runs) and a separate
  build about 1.6×; NFR-15's tuning-1 ratios would move by roughly that much times E94's 1.2× ratio to the cold
  reference, an estimate, not a measurement.

## #17: changed-line mutation cost (TK-13, SW-33, TQ-4, TQ-7, §7.11)

Probe: `Probes/CostStudy/mutation/`; tables: `Probes/CostStudy/results/mutation.md`. A pilot on a
convenience sample, not the M0 row's subsample of VA-7's tuning split: the ten PRs with a fresh Tier 2
report carrying E94's timing (the nine of #16 plus argument-parser 933; 9 repositories). Provider:
SwiftMutator `9d7c9fc` (0.1.0), release build, run from a fresh local clone of each head:

```bash
swift-mutator run [-c <config>] --since <base> --changed-lines --skip-update-check -o report.txt --report json:report.json
Probes/CostStudy/mutation/run-all.sh ...      # one PR at a time, waits for the load to fall below 4
python3 -I Probes/CostStudy/mutation/summarize.py <realrepo>/repos <scratch>/tier2,<realrepo>/results-v3 runs runs2 runs-cfg runs-cfg2 runs-full
```

30 runs between 12:18 and 13:04, two rounds per PR with SwiftMutator's defaults, two per config
variant (custom-dump 170 with `swift test` instead of its guessed xcodebuild; argument-parser 961
skipping its 22 head-failing tests), one `stopAtFirstFailure: false` run per PR with mutants. Load
before each run median 3.54 (max 3.95), after median 3.88 (max 7.83). H and T2 are E94's head
build+test and total from another run of the same PR. argument-parser 933's v3 run held a 9 s
thermal sleep inside R11's build, in both its H and its T2.

| Figure (one observation per PR, TQ-4 configuration) | All 10 PRs | 6 PRs with mutants |
|---|---|---|
| Mutation wall (s) | 37.1 / 123.2 | 68.5 / 209.4 |
| ÷ head build+test (H) | 1.66 / 2.42 | 2.03 / 8.02 |
| ÷ Tier 2 (T2) | 0.38 / 0.55 (0.40 with 933's sleep taken out) | 0.44 / 0.55 |
| Tier 2 ÷ H (SM-8, no coverage) | 4.16 / 8.09 | 4.76 / 21.59 |
| (Tier 2 + mutation) ÷ H, its own figure | 5.90 / 9.62 | 7.08 / 29.61 |

- **No run of the 30 exceeded 0.66× its Tier 2** (a single full-kill-list run of numerics 352). That
  maximum and the n=6 p90s lean on service-lifecycle 250, whose Tier 2 is about 87 % hang time; against
  its Tier 2 without R01's timeouts (about 70–75 s) its mutation run (206–225 s) would be about 3×.
- **Where the time goes:** SwiftMutator's coverage run (0.84× H, p90 1.01, n=10) and its baseline phase
  (the build with every mutant's switch compiled in, the baseline test run and a timed run; 0.92× H,
  p90 1.33, n=6). The mutants took 0.07× H (median 2.8 s, 0.28 s per mutant) under SwiftMutator's
  SwiftPM defaults, which run bundles directly on up to 4 workers. 961's skip configuration ran
  `swift test` serially on one worker without direct bundle runs: 2.1 s per mutant.
- **Timeouts:** in service-lifecycle 250, 4 or 5 of 7 mutants hang its async tests (23–26 s each, rerun
  once): mutant phase 6.0–6.7× H. One hung mutant was killed on its rerun in round 1 and timed out in
  round 2.
- **Mutants:** 37 on changed lines over 10 PRs (0, 2, 2, 4, 7, 10, 12; four PRs had none and exited 0
  with no report, as SW-33's row expects, after paying the coverage run, 0.74–1.17× H with 933's sleep
  taken out). 28–29 killed, 4 survived, 4–5 timed out; none dropped or failed to build.
- **"Not covered" (SW-33).** Two more mutants were dropped by SwiftMutator's coverage run before
  testing. They appear only in `results.jsonl`'s header list `mutantsNotCovered`: no tested mutant had
  `activated: false`, and the JSON report's `notCovered` count was 0 in every run. SW-33 maps "not
  covered" from `activated: false`, so it would miss them; the core would have to read the header list.
- **TQ-7.** Under `stopAtFirstFailure: true` (SwiftMutator's SwiftPM default) every kill is marked
  incomplete (`isComplete: false`, 0 of 57 complete): the names are all the tests that failed before
  the stop (1 to 12), but later tests never ran. With `stopAtFirstFailure: false` (single
  observations), 25 of 28 kills were complete and 3 exceeded the 20-name cap; it cost +0.4 to +12.0 s
  of mutant phase per PR (service-lifecycle 250 left out: timeout-dominated). In TQ-7's configuration
  the headline reads wall 37.1 s (p90 127.5), 1.69× H (p90 2.89), 0.39× Tier 2 (p90 0.57), n=10. The
  [V] fields hold (`killedBy` ≤ 20 names, `failedTestCount` uncapped); the mapping onto ID-1 keys stays
  **[U]**: Swift Testing kills carry display names and `file:line`, not module or suite paths.
- **What revid would have to pass:** a configuration that skips head-failing tests (a failing baseline
  stops SwiftMutator: 961 exited 3 after 61 s), and SwiftPM's `swift test` for a package with an Xcode
  workspace at its top (custom-dump 170 took about 2.5× through xcodebuild, half of it xcodebuild's
  setup and queries, half its one-worker mutant phase).

**Answers.** §7.11's rule is not numeric. On these ten PRs changed-line mutation cost 0.38× a Tier 2
run on the median PR and 1.66× a head build+test, most of it SwiftMutator's own two build-and-test
passes; a PR whose mutants hang its tests pays up to 6–7× H in timeouts. That is not costly next to
the matrix; whether it is cheap enough to pull TK-13, TQ-4 and SW-33 forward to M3 is the M0 exit
decision. (Tier 2 + mutation) ÷ H is reported apart: mutation is not part of Tier 2, SM-8 or NFR-15,
and VA-2's 5× line applies to Tier 2 alone. The M0 row's subsample measurement and VA-7's
mutation-score **[U]** remain open. Not measured: reuse of revid's build or coverage, `--skip-coverage`,
larger production diffs (the largest here is +35 −10 lines). Earlier-draft statements withdrawn: "less
than half of Tier 2 in every run" (6 of 30 runs were above 0.5×), "inside the 2–5× range at 5.90×",
"not covered as SW-33 maps it", and "a kill stops at the first failed test" as a count of names.

## #18: SW-20, a failing property's shrink against the watchdog

Probe: `Probes/ShrinkProbe` (README, `run.sh`, `measure.py`, `revid-run.sh`, `Captures/swift-6.4/`).
swift-property-based 2.0.1 (the planted fixtures' pin), debug builds as revid builds, each test run
alone and serially (`swift test --skip-build --build-system swiftbuild --disable-xctest --filter
'\.<name>\(' --event-stream-version 6.4 …`). 12 failing properties; five `*Slow` variants add a 10 ms
`Task.sleep`, which cost 14.0 ms per call in practice. The exact invocations are in the README. Load
1.7–3.6 (uptime before and after each step).

**The library (read from its 2.0.1 source):** shrinking is on by default on Swift 6.2 and later (the
`EnableShrinking` trait). After the first failing trial a greedy loop tries each candidate of the
current input and accepts the first that still fails, with no cap on steps, candidates or time; its
only exit is task cancellation, which records no issue. Every shrink run's issues, and the first
failing trial's, are dropped, so the event stream shows nothing between `testStarted` and the end of
the shrink: the first failure came at most 0.06 s in, and no `issueRecorded` instant precedes the
test's end (170 runs).

**Candidates tried while shrinking** (fast and slow runs pooled; the count does not depend on the
body's cost):

| Shape | n | Median | p90 | Max | Total cost per candidate at which the median reaches 120 s |
|---|---|---|---|---|---|
| Int, rare failure (17 of 20 runs failed) | 17 | 56 | 72 | 83 | 2.1 s |
| String, length threshold | 25 | 115 | 174 | 184 | 1.0 s |
| Int, whole range | 25 | 149 | 165 | 169 | 0.81 s |
| Array of ≤ 100 ints | 25 | 319 | 392 | 438 | 0.38 s |
| ≤ 20 arrays of ≤ 20 ints | 25 | 1,091 | 1,443 | 1,728 | 110 ms |
| ≤ 50 three-field structs | 30 | 6,696 | 16,045 | 20,776 | 18 ms (7.5 ms at p90) |
| ≤ 200 three-field structs (fast body only) | 20 | 170,473 | 194,828 | 243,174 | 0.70 ms total: a body of 0.59 ms (0.50 ms at p90) plus the library's 0.11 ms |

- **Test time with the 14 ms body:** ints, strings, int arrays and nested arrays stayed under 21 s
  (n=5 each, p90 = max). ≤ 50 structs: median 78.1 s, range 25.2–266.7 s (n=10), 2 of 10 runs over
  120 s. Test time = −0.72 s + 14.03 ms × calls over the 30 slow runs (largest residual 9.2 s). With
  fast bodies only ≤ 200 structs took long: median 18.8 s, max 32.8 s (n=20).
- **A flat 300 s watchdog** would have covered every ≤ 50-struct observation (max 266.7 s), but not
  most ≤ 200-struct runs once the body passes about 2 ms (16 of 20 observed counts at a 2 ms body
  plus 0.11 ms of library cost, 14 of 20 at 2 ms per candidate in all; all 20 from about 2.4 ms of body). The earlier draft's "no ≤ 200-struct shape
  at 2 ms or more" is withdrawn.

**Through `revid pr`** (`Probes/ShrinkProbe/RevidRun`, a two-commit package whose head adds a ≤ 50-struct
and a nested property with the 10 ms body, both green on head and red on base code; the base already
depends on the library, so SW-9 does not gate R01). Each run a single observation:

| Run | Watchdog | Struct row: R01, primary | Nested row | R01 arm (s) |
|---|---|---|---|---|
| run1 | 120 s | UNATTRIBUTED, gate (Indeterminate) | FAIL, N1 | 399.2 |
| run2 | 120 s | FAIL, N1 | FAIL, N1 | 233.0 |
| run3 | 60 s | TIMEOUT, N1i (note) | FAIL, N1 | 302.5 |

- **run1 never read TIMEOUT.** The in-process run was stopped at 133.6 s; the alone rerun then
  finished (about 110 s, inferred from the timing; its workspace was not kept), E17 discarded that
  outcome and ran the test "together" again, and that third shrink was stopped: a stopped together run
  reads UNATTRIBUTED. No warning was printed.
- **A TIMEOUT changes the new test's verdict** from N1 "Demonstrates change" to N1i "Fails on old code
  for an incidental reason" (run3), the false reading SW-20 warns of.
- **EX-5 repeats re-shrink.** R01 spent 151.5 s on 4 repeats in run2, 125.0 s of it the struct row's two
  shrinks (70.0 + 55.0) and about 19 s the nested row's; and 160.7 s in run3, about 32 s of it the
  nested row's. Head build + test was 14–15 s; the multipliers (20.6–30.1×) are illustrative for this
  synthetic package, not SM-8 evidence.
- **Shrinking cannot be turned off from the command line:** `--disable-default-traits` reaches only the
  root package (one try, no log kept); only `.shrinking(false)` or `traits: []` on the dependency do.

**At 04a656e** (after E101, E110, E111): the same package, three more runs at the default 120 s watchdog
(`Probes/ShrinkProbe` README, "At 04a656e"; captures `revid-at04a656e-run{1,2,3}.txt`):

| Run | Struct row: R01, primary | Nested row | R01 in-process run (s) | Alone reruns (n, s) | Repeats (n, s) |
|---|---|---|---|---|---|
| run1 | FAIL, N1 | FAIL, N1 | 97.8 | 0 | 4, 289.3 |
| run2 | FAIL, N1 | FAIL, N1 | 125.1 | 0 | 4, 236.3 |
| run3 | TIMEOUT, N1i (note) | FAIL, N1 | 142.2 | 1, 125.0 | 4, 213.3 |

- run3 reads TIMEOUT, so N1i, at the default watchdog; the 30354c6 runs showed it only at 60 s.
- None read UNATTRIBUTED; none of the three had an alone rerun that finished, the case behind run1's.
- EX-5's repeats re-shrank every time: 213.3–289.3 s per run.

**On real property tests** (`Probes/ShrinkProbe/RealPackages`, README and `results/`; in the VM, revid
`04a656e`, debug builds).

- **The packages:** 10 public packages that use swift-property-based and build. They were picked by
  hand: 13 of the 31 that depend on it, of which 3 did not build. They resolved the library at 2.1.0
  (5), 2.0.1 (4) and 2.0.0 (1); the shrink loop is the same uncapped loop in all three.
- **The property tests:** 956, with the library's shrinking trait on in all. But 134 of them, every one
  in HTTPErrors and RESTService, draw only a `Shrink.None` seed, so they cannot shrink.
- **The mutants:** 99 single-line operator mutants of the code under test. 39 made a property red, 9
  of them by crashing the test process. In all there were 160 red results, from 150 distinct property
  tests: 105 failures (from 30 of the mutants) and 55 cut short by a crash. 36 of the 55 were cut within
  0.29 s of their start; the other 19 were in the last target run of their stream, bounded only by its
  wall time (at most 11.3 s).

Findings:

- **Failing shrinks are short.** 61 of the 105 failures shrank, a median of 8 accepted steps and at most
  89 (the library's "shrunk down from … after N iterations"). The other 44 named an unshrunk input
  (41 of them `Shrink.None` seeds) or none.
- **Inside the full run,** every failure finished, shrink included, within 3.106 s.
- **Alone,** as EX-9 reruns a test: the 55 failures that ran alone failed again within 0.520 s.
- **Through `revid pr`** (the mutant with the longest alone run, per package): no property row read
  TIMEOUT in 10 runs. Only 4 of the 10 mutants had a failure that shrank (9 failures, at most 89
  steps); 5 were crash mutants. 8 runs had no TIMEOUT cell, with a longest silence of 18.8 s. The
  other two had 8 TIMEOUT cells, none from a shrink:
  - Grafluent m5: 6 cells, three example tests on fixed 3- and 4-vertex graphs that the mutant sends into
    an endless loop. They pass in under 2 ms at the SHA.
  - remix-llm: 2 cells, an audio-render test that writes nothing for over 120 s, at the SHA too.
    That is SW-20's general case.
- **Crashes, not shrinks:** HTTPErrors (16) and teleprompter (18) read UNATTRIBUTED from crash mutants'
  E101 reruns (teleprompter used all 100). The two runs on crash mutants that hang or run long took
  4,258 s and 8,137 s.
- **One property stopped alone, most likely by a hang:** Grafluent's `globalCuts`, in 1 of 3 alone runs
  on the mutant (121.0 s silent; the other two trapped within 0.07 s). That run was not sampled. Rerun
  alone, it and a sibling property were silent until a cap of 300 one-second polls in 5 of 16 runs, and
  every other run trapped on a precondition. In four further alone runs (`pbt-sample-vm.sh`, 2 per
  property) still going after 60 s, every sample of the test's thread was in swift-property-based's
  trial loop, inside the mutated `nagamochiIbaraki`, and none in its shrink loop: a trial input that the
  mutant sends into a loop still running after 61 s.
- **Crash-cut properties:** 25 never ran alone in the first pass. Eight that had looked long (11–58 s,
  timed to the stream's last event rather than to their own process's end) were rerun alone 6 times
  each (`pbt-repeat-vm.sh`, 3 per mode; its off half kept shrinking on):
  - Grafluent's 6 pass in ≤ 0.243 s: they were bystanders when another test trapped.
  - GrafluentCollections' 2 trap themselves within 0.09 s.
- **Slow passing properties come closer:** remix-llm's `propriedade36` ran 51.8 s alone with no event
  in between, 43 % of the default watchdog. In the full green run (55.2 s) other tests' events kept
  the longest silence to 25.6 s.

**Answer (SW-20).** Answered: the mechanism (uncapped, silent to revid's watchdog, E16) and the
threshold for an alone run, which is what decides TIMEOUT (body cost × candidates > 120 s). In revid's
first run and its together reruns the trigger was the target's whole run passing 120 s (the swiftbuild
defect in "SW-20's watchdog on a real package", fixed by E110: since then it is 120 s without a test event there
too), so a shrink below that threshold could still be stopped there and end UNATTRIBUTED (run1's mechanism), with candidate counts by shape spanning three orders of
magnitude and heavy-tailed within a shape (≤ 50 structs: p90 2.4× and max 3.1× the median). No fixed or
scaled watchdog fits that spread. What the data support, all of them PRD changes rather than profile
tweaks: a disclosed sub-kind on randomised rows (for example a `TIMEOUT` or `UNATTRIBUTED` marked
"possibly shrinking", which N1i does not read as incidental); keeping a finished alone rerun's outcome
for the rerun test itself (EX-9 sends "the rest" to UNATTRIBUTED, and §6.5 defines TIMEOUT as the
watchdog firing while the test ran alone, so reading a stopped together run as TIMEOUT would redefine
it); and pricing EX-5's re-shrinking in VA-9 (c), or not repeating TIMEOUT cells on randomised rows.
Those
changes answer the synthetic shapes, which still read TIMEOUT at 04a656e (run3).

On real property tests it did not happen:

- **The sample:** 105 failures (97 distinct properties) in 10 packages finished in at most 3.1 s,
  shrink included (61 shrank), 39 times short of 120 s. The 55 that ran alone took at most 0.52 s.
- **Through revid:** no property row read TIMEOUT in 10 `revid pr` runs. The 8 TIMEOUT cells were a
  mutant's endless loop and a slow test at the SHA.
- **What did reach UNATTRIBUTED:** crash mutants (#19's subject).
- **The closer call:** a slow passing property (51.8 s silent alone), SW-20's general case, not
  shrinking.

So the 120 s default fits the failures observed here, and the changes above are not needed for them.
Every failure came from a cheap body: no slow property failed, so a failing shrink of one as slow as
`propriedade36` (about 0.43 s per evaluation) was not measured. The changes remain the remedy if a real
package shows the expensive shape: a costly body over a large structured input.

None of the ten M0 packages contains a property test (0 files at HEAD), so VA-9's (a) and (d) would read
0 on them, and a repository's first property tests are gated by SW-9 anyway (§12.10).

Not measured: Swift 6.3, Linux, release builds.

The real-package sample is small and hand-picked: 4 of its 10 packages come from one author, and its
mutants are operator changes rather than real regressions. Its failures are not independent trials
either: 105 failures from 30 mutants (the 9 crash mutants gave none), 61 of the failures shrank. If the 10 packages were a random sample, 0 of
10 would bound the share with a long shrink at about 26 % (one-sided 95 %). They were hand-picked, 2
cannot shrink at all, and each was tested through a few mutants, so no rate is claimed.

## #19: crash-rerun cost on a real package (EX-9, SW-19)

Probe: `Probes/CostStudy/crash-rerun/`; tables: `Probes/CostStudy/results/crash-rerun.md`. The
real-repository run had no isolated rerun, so one was planted: swift-log `b8b0487e6f78`
(`LoggingTests`, 172 Swift Testing tests) and swift-argument-parser `56a2bc5f22e0`
(`ArgumentParserUnitTests`, 244 of 575) were each copied into a two-commit repository whose head adds
one Swift Testing test that calls `fatalError`, as a free function (`free`), in a suite that sorts
first (`first`, swift-log only), or without the trap (the control):

```bash
Probes/CostStudy/crash-rerun/make-repo.sh <clone> <sha> <target> <dest> [free|first|pass]
Probes/CostStudy/crash-rerun/run.sh .build/release/revid <repo> <out> <label> <runs>   # revid pr --base HEAD~1 --head HEAD --format json
python3 -I Probes/CostStudy/crash-rerun/summarize.py <out> -x swift-argument-parser.1 swift-log swift-log-first swift-log-pass swift-argument-parser swift-argument-parser-pass
```

Trap runs: swift-log 5, `first` 3, argument-parser 3 (a fourth overlapped a stray run for about 30 s
and is left out); controls 3 each. Load 1.52–4.42 for the trap runs, 5.0–14.8 for the controls.
Figures from E94's block; p90 = max for n=3.

| Variant | n | R11 reruns (s) | s per rerun | ÷ R00's whole Swift Testing run | ÷ head B+T | Whole run (s) |
|---|---|---|---|---|---|---|
| swift-log, `free` | 5 | 150.9 / 156.2 | 1.48 / 1.53 | 65.4 / 73.6 | 11.6 / 11.9 | 197.9 / 204.7 |
| swift-log, `first` | 3 | 140.2 / 142.8 | 1.37 / 1.40 | 62.0 / 67.0 | 10.8 / 11.0 | 186.3 / 189.4 |
| swift-log, control | 3 | 0 | – | – | – | 38.1 / 38.7 |
| argument-parser, `free` | 3 | 175.5 / 179.1 | 1.72 / 1.76 | 36.1 / 36.6 | 5.6 / 5.7 | 275.6 / 277.7 |
| argument-parser, control | 3 | 0 | – | – | – | 100.2 / 105.6 |

- **Every trap here used the whole budget,** because 100 or more tests were pending when the process
  died (a trap at the start of a parallel run left 151–245 pending): 100 alone reruns, 1 together run
  and the selection's 1 alone, 102 in R11 every time; R01 ran its selection only, 1 rerun. A later trap,
  leaving fewer pending, was not probed.
- **A rerun costs about one `swift test` invocation** (medians 1.37–1.72 s, 1.34–1.76 s per run), comparable to a one-test selection
  run in the same arms (1.3–1.7 s). That it is mostly SwiftPM's start-up is an inference, not a
  measured breakdown; SW-19's remark that the cost grows with binary load time was not tested (two
  binaries, no bundle sizes). "s per rerun" includes the one together run.
- **Against the control,** R11's reruns added 151 s and 176 s (timed by E94); whole runs grew by +160 s
  and +175 s. The controls ran under heavier load, which also inflated their head build+test, so E94's
  multipliers (2.77 → 15.26, 2.60 → 8.80) are not on a common denominator; over the trap runs' median
  head build+test the controls read 2.93× and 3.19×.

**Cells.** A free function's key (`Module/name()`) sorts after every suite test (`Module.Suite/name()`)
because `.` < `/`, so it falls past the limit whenever 100 or more pending tests sort before it, true in
every `free` run. Then its full-run cell is UNATTRIBUTED, the row is Indeterminate (gate) instead of
N4, and CR1 fires with "101 tests rerun alone, none crashed", wrong twice: 71–145 pending tests were
never rerun, and the 101 includes the selection's alone rerun, which did crash. 70–144 innocent rows
read UNATTRIBUTED. In `first` the trap is CRASH and N4 reads, but 51–64 neighbours are still
UNATTRIBUTED.

**Answers at 30354c6.** §16 M0's crash-rerun cost, partly: 2 packages (M0 asks for ≥ 10), 11 counted trap runs, a
synthetic trap at the start of the run, Swift Testing only (XCTest under `--parallel` already isolates
each test). At 30354c6 a crashed Swift Testing process with ≥ 100 pending tests cost about 100 `swift test`
invocations, medians 140–176 s and 5.6–11.6× head build+test (per run 137–179 s, 5.4–11.9×). EX-9's acceptance ("its neighbours get real
outcomes") failed whenever more than 100 tests were pending. Defects found at 30354c6 (since fixed by
E101, below): CR1 ignored the overflow
(`CrashAttribution.unreproducedCrash`); its evidence summed reruns and ORed the flag across the full run and
the selection batches (`ChannelPhase.absorb`); pending reruns followed `TestKey` order, so whether the
culprit was found depended on its name (rerunning the tests that had started first would fix this case);
and running bundles directly or batching would cut most of the cost.

**After E101.** The same three trap variants re-measured with E101's reruns: the release build, the
same two-commit repositories (`run.sh`, `summarize.py`), n = 3 each, one run at a time, 1-minute load
4.7–11.6 before and after the runs; per run, medians and cells in `Probes/CostStudy/results/crash-rerun.md`,
"After E101". Median / nearest-rank p90 (the maximum, as n = 3), from E94's block.
R11's `reruns` count every rerun process (alone, half and together) plus the selection's one alone run,
which is CRASH every time; before E101 that was 102 processes in every run:

| Variant | n | R11 rerun processes | R11 reruns (s) | ÷ head B+T | Whole run (s) | Before E101: reruns (s) / whole run (s) |
|---|---|---|---|---|---|---|
| swift-log, `free` | 3 | 4 / 6 | 7.2 / 9.8 | 0.47 / 0.63 | 59.6 / 63.9 | 150.9 / 156.2 and 197.9 / 204.7 |
| swift-log, `first` | 3 | 10 / 10 | 14.2 / 15.1 | 1.11 / 1.14 | 59.5 / 59.6 | 140.2 / 142.8 and 186.3 / 189.4 |
| argument-parser, `free` | 3 | 8 / 9 | 15.1 / 16.2 | 0.46 / 0.49 | 112.7 / 115.1 | 175.5 / 179.1 and 275.6 / 277.7 |

Per run, R11's rerun processes were 6, 4, 4 (swift-log `free`), 10, 10, 9 (`first`) and 9, 8, 8
(argument-parser), so 3–9 for the full run alone; they vary because which tests had started when the
trap fired depends on timing. A rerun process still costs about one `swift test` invocation (medians
1.44–1.86 s). In every run the planted test is CRASH in R01 and R11 with primary N4, no cell in any arm
is UNATTRIBUTED (every other R11 row has a real outcome: swift-log 182 PASS; argument-parser 553 PASS
and the 22 pre-existing ERROR rows), CR1 does not fire (the only run finding is C3, a test-only PR), no
arm records an unreproduced crash, and neither the header nor any arm has a warning. Whole run ÷ head
build+test: 3.88 / 4.11, 4.52 / 4.64 and 3.44 / 3.49.

**Eleven tuning-1 packages (VM).** E101's reruns on 11 more packages, in the Tart VM `revid-corpus`
(`crash-vm.sh`, `crash-vm.tsv`; tables in `Probes/CostStudy/results/crash-rerun.md`, "Eleven tuning-1
packages"): tuning-1 PRs whose two sides build without repair, one per repository, the 13 with the most
Swift Testing `@Test` declarations in one test target (37–385) less swift-homomorphic-encryption (too slow)
and LiveAudioServer (it pins swift-testing 0.99.0, whose stream revid does not read). Each at its landed
head plus the planted test, run as the corpus build runs it (`--tier 2`, its cutoff, `docs/corpus/revid.yml`)
by a release build of `330f04a`, 2026-12-10, one run at a time, n = 1 per package and variant. Besides the
control and `free`, the planted test sleeps in R11's full run only (filtered runs trap at once) so that it
traps after every other test of its target has ended (`late`, 11 packages) or about half way (`mid`, the 2
packages whose target segment lasts at least 0.5 s); where it fired is read from the full run's event stream
(`streams.py`), and every `late` run had it as the only test running and none unstarted. Ranges across
packages, median in brackets; seconds from E94's block:

| Variant | Runs | Running / pending at the crash | R11 rerun processes | R11 reruns (s) | R11 reruns ÷ head B+T | All arms' reruns ÷ the run | Whole run − control (s) |
|---|---|---|---|---|---|---|---|
| `free` | 11 | 1–19 / 38–386 | 2–12 (7) | 10.0–73.2 (49.1) | 0.41–3.17 (1.31) | 0.16–0.45 (0.32) | +5.9 to +102.8 (+78.0) |
| `mid` | 2 | 2 / 2 | 4, 4 | 26.2, 26.5 | 0.89, 1.04 | 0.23, 0.25 | +59.1, +58.8 |
| `late` | 11 | 1 / 1 | 2 (1 on one package) | 4.7–14.0 (12.9) | 0.16–0.52 (0.36) | 0.08–0.17 (0.14) | +6.7 to +53.8 (+45.1) |

- **The count follows E101's rule in all 24 trap runs:** with at most 8 tests running, R11's rerun processes
  are the running tests alone, one together run when the pool is not empty and one for the crash of the
  selection run R11 reruns as R01's pure partner; Yashima's 19 running were halved (10 and 9), and the
  crashed half's 8 running ran alone, 12 in all. So the cost follows the tests running at the crash, not the
  pending ones, which run together (one process per `--filter` chunk; one chunk in every run here): 386 pending cost 2 processes on swift-semantic-string,
  92 cost 12 on Yashima. Fewer than 100 pending (all `late` and `mid` runs and four `free` runs, 38–92)
  changes nothing, since E101 has no per-test limit; no budget was approached: E101 gives each runner call 100 rerun processes (the full run and each selection run their own), the most one call used was 11 (Yashima, R11's full run), and the most in one `revid pr` run 13 (12 in R11, 1 in R01). On
  swift-semantic-string R01 is HARNESS-INCOMPATIBLE (SW-9: its manifest reads files), so R11 had no
  selection to rerun.
- **A rerun process costs one `swift test` invocation, 6.38 s in this VM** (median of 46 arms' seconds per rerun process, 125 processes; per arm 4.69–7.56; E94 records no single-process times),
  about 4× the host's: one-test selection runs in the same arms took 5.4–7.1 s. That it is the VM's
  invocation cost rather than the packages' tests is an inference from those figures; why the VM is 4×
  slower is not measured.
- **The whole run grows by more than the reruns:** EX-5 repeats the planted row twice on R01 and R11
  (11–15 s per arm), R01 reruns its selection's crash (5.5–7.6 s), and a `late` trap sleeps 5.0–6.9 s
  first. E94's multiplier: control 2.34–3.33 (2.93), `late` 2.13–4.52 (3.91), `free` 2.53–7.58 (5.17).
- **Cells:** in all 24 trap runs the planted test is CRASH in R11 (and in R01, except on
  swift-semantic-string) with primary N4; no other row differs from the package's control; nothing is
  UNATTRIBUTED, CR1 does not fire, no arm records an unreproduced crash and no run has a warning.

**Answers with E101.** §16 M0's crash-rerun cost on 13 packages (≥ 10): a Swift Testing crash costs one
`swift test` invocation per test running at the crash (halved above 8), plus one together run for the rest
and one per crashed selection: 2 processes for a trap after the rest of its target (1 on swift-semantic-string, whose R01 is gated, so
there is no selection to rerun; 0.16–0.52× head build+test in the VM), 2–12 for one at the start (host 0.46–1.14×, VM 0.41–3.17×), at 1.3–1.9 s per process
on the host and 4.7–7.6 s in the VM (per-arm averages). EX-9's acceptance holds on all 13: the trap is CRASH, its neighbours
get real outcomes, and CR1 does not misfire. Not covered: real crashes (the trap is planted, one per run),
crashes in XCTest (one process per test under `--parallel` already), and more than 19 tests running at once.

## #20: peak extra disk (NFR-19)

Probe: `Probes/CostStudy/disk/`; table: `Probes/CostStudy/results/disk.md`. `sample.sh` runs `revid pr`
and samples `du -sk` of its run directory (`$TMPDIR/revid-arms/<uuid>/`) every 2 s; `reference.sh`
writes each side's tree as revid does and runs `swift package resolve` and a cold `swift build
--build-tests --build-system swiftbuild`. Budget = both trees plus both `.build`s. One sampled run and
one reference per PR (single observations), load 1.5–8.1.

```bash
Probes/CostStudy/disk/run-all.sh .build/release/revid <realrepo>/repos <scratch>/disk/out
python3 -I Probes/CostStudy/disk/summarize.py <scratch>/disk/out
```

| PR | Hybrids run | Peak (MiB) | Budget (MiB) | Peak ÷ budget | Other run files, max over samples (MiB) |
|---|---|---|---|---|---|
| swift-log 522 | R01 | 211 | 211 | 1.00 | 1.2 |
| swift-numerics 352 | R01+R10 | 319 | 317 | 1.00 | 1.2 |
| swift-async-algorithms 451 | R01+R10 | 553 | 555 | 1.00 | 2.7 |
| swift-argument-parser 961 | R01+R10 | 701 | 697 | 1.01 | 4.4 |
| swift-case-paths 248 | R01+R10 | 2,123 | 2,098 | 1.01 | 6.4 |
| crash repository (102 R11 reruns) | R01 | 714 | 702 | 1.02 | 8.2 |

- Peak ÷ budget: median 1.00, p90 = max 1.01 (n=5 PRs; 1.006 for 961, 1.012 for 248), and 1.018 for the
  crash repository. The peak is the two workspaces; the excess is the hybrids' extra test objects and a
  few MiB of per-arm run files. Trees are 0.4–2.5 MiB a side, `.build` 104–1,050 MiB a side. These
  references were built in OUT, at a path whose length against revid's workspace was not recorded. In the
  VM, a shorter reference path moved references by 0.5–1.6 % (below), so these ratios carry an error of
  unknown size and sign.
- Both workspaces coexist from the head build to the end (≥ 90 % of the peak for 22–121 s of 53–221 s).
  The run directory was removed at the end of every run, and the shared SwiftPM cache did not change
  (dependencies already cached).
- Not audited: `$TMPDIR` outside `revid-arms` and Foundation's temporary directory, where each `swift
  test` creates a SwiftPM `TemporaryDirectory.*` and a test's temp files land (E15); a run stopped
  mid-build left two SwiftPM lock files there once.

**A first run with empty SwiftPM caches** (`cold-cache.sh`, in the Tart VM because the PRs are third-party
code; table in `Probes/CostStudy/results/disk.md`). Five tuning-1 PRs from five other repositories, the ones
with the most pins (25, 8, 7, 6, 5) among those that build without repair: mattpolzin/VaporOpenAPI #22,
gaelic-ghost/MaxVol #2, GraphQLSwift/DataLoader #37, MountebankSwift/MountebankSwift #90 and
drewmccormack/Forked #20, revid `0289496` at `--tier 2` with the corpus build's cutoff and configuration,
both SwiftPM caches emptied before revid's run and again before the reference.

- Peak ÷ budget 1.002, 1.022, 1.002, 1.002 and 1.003 (n=5, single observations; these PRs were not run
  warm). On four PRs the peak is 1.6–4.3 MiB over, with hybrids (DataLoader #37, Forked #20) or without:
  1.1–1.6 MiB of per-arm run files, plus 0.2–3.2 MiB in the workspaces, whose content was not recorded.
  MaxVol #2's 19.6 MiB comes from its hybrid swaps: each workspace grew when its swap rebuilt, ending 12.8
  (`base`) and 5.1 MiB (`head`) over its reference side. These are single sampled peaks. In an earlier run
  at the same commit, MountebankSwift #90 peaked 1.6 % higher on one 2 s sample at the end of its head build.
- The reference is built at a path exactly as long as revid's workspace. A first run of three of these PRs
  with references at a shorter path gave 1.017–1.035, VaporOpenAPI #22 42 MiB over with no hybrid. On that
  PR's base, `excess.sh` found two things. The pure arm's two `swift test --skip-build` runs (0 Swift Testing
  tests, 2 XCTest tests) added nothing to the workspace. And a reference at revid's path length holds within
  1.9 MiB (0.14 %) of revid's `base/workspace`. So the earlier excess was the reference's, not revid's. The
  likely cause is its shorter path, which build outputs embed; that is inferred, not tested. Moving to revid's
  path length made the references 0.5–1.6 % larger.
- The shared caches grew by 64–384 MiB, within 0.4 % of the reference's cold builds from empty. All five
  commit `Package.resolved` at both sides, so no cutoff resolution ran: its cache growth is not measured.
  By `du` the caches are 5.5–15 % of the budget on top of the run directory; by the volume's blocks they
  are not extra, apparently because each workspace's `.build/repositories` is an APFS clone of the cache
  (inferred from the sizes): the `df` delta peaked at 0.87–0.98× of the budget, the caches included.

**Answer (NFR-19).** Measured on 10 repositories, M0's minimum. On a first run with empty caches, with the
reference built at revid's path length, the peak exceeds two trees plus a cold build each by 0.2–0.3 % on
four of five PRs and by 2.2 % on MaxVol #2, whose workspaces grow when the hybrid swaps rebuild them. Those
are single sampled peaks, and one repeat moved 1.6 % on one sample. The caches grow by what any first build
adds. With a warm cache (5 earlier PRs and the crash run) the peak was within 2 % of references built at an
unrecorded path length, an error of unknown size and sign (in the VM, a path change moved references by
0.5–1.6 %).
NFR-19 holds only if the hybrids' extra objects count as build products, and the per-arm run files (a few
MiB) sit outside the strict budget. NFR-19 now allows 5 % over the budget (decided after these runs), so the
measured 0.2–2.2 % passes.
Not measured: a cutoff resolution's cache growth, and crash reports outside the run directory (ReportCrash
wrote 52, 2.0 MiB, during #19).

## tuning-1: the random-sample arm's tuning draw (§13.3, §16 M0)

Unlike the sections above, these are corpus figures. tuning-1 is the first draw of §13.3's random-sample
arm (E107; files and workflow in `docs/corpus/README.md`), and every figure in this section is computed
from its committed records alone, except one noted figure read from the clones. Script and full output:
`Probes/CorpusProfile/summarize.py`, `Probes/CorpusProfile/results/tuning-1.md`.

```bash
python3 -I Probes/CorpusProfile/summarize.py tuning-1 > Probes/CorpusProfile/results/tuning-1.md
```

- **The draw.** 150 of the tuning split's 3,414 repositories (PackageList@b78920e, as of 2026-12-01),
  k = 3. 94 of the 150 have no ordinary merged PR in the two-year window, so the draw is 134 PRs from 56
  repositories (36 give 3, 6 give 2, 14 give 1).
- **The screen** (`corpus screen`, revid `5138bae`, rule table `b1ee29d26efd`) is `classify` on each landed
  pair. It is static, so it covers all 134 drawn PRs. `screen.json` was re-screened at `795f5c8` to add VA-9
  (e)'s field; every other value, and `sheet.tsv`, is unchanged.
- **The build** (`corpus build`, revid `8ed7f41`, after E108) ran R00 and R11 at `--tier 0` with EX-10's
  cutoff at the merge day, on Swift 6.4, in a Tart macOS VM (VirtualMac2,1, 6 CPUs, guest macOS 27.0
  build 26A428) on 2026-12-04 (E107's safety note). The Setup table above does not describe it.
- **Intervals.** Each share has a Wilson 95 % interval, which treats PRs as independent, and a cluster
  interval (ratio estimator, repositories as clusters), which allows for up to 3 PRs from one
  repository. VA-9 (a)'s share of 0 also gets a repository-level bound, and (e) is a share of repositories
  (a Wilson interval over the 56, no cluster interval).
- **Not precision.** Tuning-split figures are never precision (§13.3). One draw of 56 repositories gives
  wide intervals; a second tuning draw would narrow them.

### Buildability by cause (§16 M0, §12.8)

| Status | PRs |
|---|---|
| builds | 100 |
| builds-with-repair (EX-4 excluded a file on a side) | 4 |
| base-broken | 2 |
| head-broken | 2 |
| both-broken | 26 |
| infra, tool-error, not-run | 0 |

- **104 PRs build on both sides** (77.6 %; Wilson 69.8–83.8 %).
- **6 of those 104 do not count as buildable** under §16 M0's "with dependencies resolved per EX-10".
  Each built with EX-10's cutoff not applied on both sides: `swift package resolve` failed on the
  cutoff pins, so the build resolved its own, unbounded pins. E107 records such a side as
  `cutoff-failed` and leaves its status `builds`, because E81 counts the case as a buildability cause.
  The six are SwiftyRemoteConfig #90 and #96, swift-openapi-hummingbird #23 and #24, and HTMLKit #211
  and #215.
- **Buildable per §16 M0:** 98 of 134 (73.1 %; Wilson 65.1–79.9 %, cluster 61.8–84.5 %). Every side of
  these PRs resolved per EX-10: from a committed `Package.resolved`, under the merge-day cutoff, or with
  no source-control pin to bound.
  39 of the 56 repositories have at least one such PR.

**Exclusion count by cause.** 36 PRs are excluded: 30 that do not build on both sides, plus the 6 above.
Each is counted once per cause on either side, so the column sums to 39: 3 PRs have a different cause on
each side.

| Cause (§16 M0) | Excluded PRs | Unbuilt base sides | Unbuilt head sides |
|---|---|---|---|
| platform | 22 | 19 | 22 |
| other | 7 | 6 | 3 |
| no `Package.resolved` and the cutoff fails (`cutoff-failed`) | 6 (all built unbounded) | 0 | 0 |
| compiler or language change (`compiler-or-language`) | 3 | 2 | 2 |
| dependency resolution | 1 | 1 | 1 |

The table reads `build.json` under the classifier's current rule. `build.json` itself, built before that
fix, records 9 `cutoff-failed` (2 unbuilt base sides, 1 unbuilt head side) and 4 `other` (4 / 2); its 3
failed-first-resolve sides read `other` now (below).

- **Platform is the main cause:** 22 of the 36. All 22 fail on both sides, and 19 read `platform` on both
  (the other 3 read `other` on the base; `build.json` records 2 of them as `cutoff-failed`). These are E107's
  platform patterns: unavailable modules, UIKit named outside a platform condition, binary frameworks with
  no macOS slice, and SDKs and deployment targets. SW-25 supports SwiftPM on macOS only.
- **The 3 unbuilt sides `build.json` records as `cutoff-failed` are not cutoff failures.** On each, the
  first, unbounded `swift package resolve` failed before any pin was read, and `BuildCauseClassifier` fell
  back to `cutoff-failed` because the build log named nothing more specific. Two of the three have no
  manifest at that revision. The classifier now reads that disclosure as no cause on a broken side: the side
  reads `other` unless the build names a cause, with the disclosure as its evidence only when the side has no
  other line. Only the disclosure that SwiftPM refused the cutoff pins still decides `cutoff-failed` there; a
  side that built (repaired or not) still counts either disclosure (E81). No named rule matched these 3 sides,
  so each reads exactly `other` now, which the table above uses. tuning-1's records keep the reading they were
  built with: revid's reports are not kept, and a draw's batches must all run under one revid binary.
- **E108's three PRs.** In the first build, apple/swift-homomorphic-encryption #196, #263 and #291 read
  `head-broken` / `dependency-resolution`. The cause was revid's own descriptor leak (E108), and all
  three build after the rebuild.

### EX-10's resolution cutoff (E81)

EX-10 lists date-bounded resolution as **[U]** (M0). 109 of the 268 sides commit a `Package.resolved`
and are left alone. The other 159 resolved under the merge-day cutoff:

| Outcome | Sides | In a PR whose sides both build |
|---|---|---|
| Applied (disclosed "resolved: cutoff") | 24 | 24 |
| Applied, could not be met for some pins | 0 | 0 |
| Not applied: `swift package resolve` failed on the cutoff pins | 12 | 12 |
| Not applied: the first, unbounded `swift package resolve` failed (no pin read) | 3 | 0 |
| No source-control pin to bound (SwiftPM wrote no `Package.resolved`) | 120 | 76 |

- **"No pin to bound"** covers packages without dependencies and packages whose dependencies are inactive
  on macOS. Read from the clones, not the records: 19 of these 120 sides have a `.package(` line in
  their manifest, and the two checked declare it only under `#if os(Linux)` or behind an environment
  variable.
- **Answer (EX-10).** The mechanism worked on 24 of the 36 sides where it rewrote pins (67 %). On the
  other 12, SwiftPM refused the rewritten pins, and those sides built with unbounded pins: the 6 PRs
  excluded above. The 3 sides whose first resolve failed say nothing about the cutoff.

### Hybrid gating (SW-9; VA-1, SM-5)

The screen records two things:

- **Package-level reasons** (`manifest_package_level`) gate every hybrid cell (HARNESS-INCOMPATIBLE,
  H1). The reason is either an inherited field that differs (`inherited_field_diff` reads `differs`) or a
  manifest the screen cannot compare (`not-compared`): changed and not static, reading files, or missing
  at a revision (E91).
- **Target-level gates** (`gated_targets`) gate one target's cells. `test_declaration_diff` reads
  `not-compared` whenever a package-level reason already gates every cell.

An unchanged non-static manifest that reads no files is compared on the convention layout and reads
`same` (E86). That applies to 16 of the 23 PRs with a non-static or missing manifest on a side.

| Screen | Differs | Same | Not compared |
|---|---|---|---|
| Inherited package-level field, drawn | 14 | 112 | 8 |
| Test declaration, drawn | 1 | 111 | 22 |
| Inherited package-level field, buildable per §16 M0 | 9 | 84 | 5 |
| Test declaration, buildable per §16 M0 | 1 | 83 | 14 |

- **Every hybrid cell gated:** 22 of 134 drawn PRs (16.4 %; Wilson 11.1–23.6 %, cluster 9.9–23.0 %),
  and 14 of the 98 buildable (14.3 %). These are the 14 with an inherited field diff (platforms 11, tools
  version 7, language modes 2, code outside `Package(...)` 2) and the 8 that cannot be compared (a
  changed non-static manifest 5, no manifest at a revision 2, a manifest that reads files 1).
- **Some hybrid cell gated:** 23 of 134 (17.2 %; Wilson 11.7–24.4 %), and 15 of 98. The extra PR has a
  test target missing at one revision.
- **The diff share** §16 M0 asks for (a test-declaration or inherited-field diff the screen could
  compare) is 15 of 134 (11.2 %; Wilson 6.9–17.6 %). It is a floor, since 8 PRs could not be compared.
- **Answer (VA-1's input).** About one drawn PR in six has every hybrid cell HARNESS-INCOMPATIBLE before
  any test runs. VA-1 and SM-5 read non-unchanged rows, and the drawn-PR share dilutes that.
  - **PRs with a non-unchanged row** (every such class reads a hybrid cell): 16 of 55 are gated, and they
    hold 1,327 of the 3,701 non-unchanged rows (36 %).
  - **Buildable PRs with such a row:** 11 of 46, holding 1,246 of 2,906 rows (43 %).
  - **How it reaches SM-5:** those rows arrive as H1, an Indeterminate reason of its own, or as B1 when the base is
    broken as well.

### Indeterminate share (VA-1, SM-5)

**VA-1's kill criterion is not triggered on tuning-1.** It asks whether the median Indeterminate share of non-unchanged
rows is above 50 %. The median is 4–7.2 % over the 46 buildable PRs that have such a row, 10–11.7 % over the 50 that build on
both sides, and 21.4 % over all 55 drawn. No PR is open any more: the 7 that were have run on macOS. Three limits:

- **PRs sit mostly near 0 % or at 100 %,** so a median says little about any one PR. 15 of the 46 (33 %) are above 50 %, 13 of
  them at 100 %.
- **It is a sample median.** For the 46 and the 50, the 95 % limits on the population's median reach exactly 50.0 %, not above;
  for the 55 they reach 87.5 %. The three answers survive 7, 7 and 5 more PRs above 50 %.
- **Determinate is not informative.** N2 and M11 (the new test does not compile, or not run, against the old code) are
  their own level, uninformative (§6.7), so they do not count. If they did, the median over the 41 buildable PRs with a
  run would be 90.6 % instead of 1.3 %.

| Population | PRs (repositories) | Median, between | 95 % limits | Median of repository means, upper | At or below 50 % | Above 50 % |
|---|---|---|---|---|---|---|
| Buildable per §16 M0 | 46 (29) | 4–7.2 % | 0–50.0 % | 25.4 % | 31 | 15 |
| Both sides build | 50 (30) | 10–11.7 % | 0–50.0 % | 33.5 % | 33 | 17 |
| Every drawn PR with such a row | 55 (35) | 21.4 % | 0.3–87.5 % | 48.3 % | 33 | 22 |

VA-1 says "the M0 corpus" and names no population, so all three are given. Its 50 % line is illustrative until M0 exit
(§5). The other 79 drawn PRs have no non-unchanged row, so they have no share. In the last line, the 5 PRs whose base
does not build count as 100 % (B1).

**Method.** A row is Indeterminate when its primary finding has that level (FI-1, §6.7).

- **macOS runs:** `revid pr --tier 2` at 6c0aeed on 35 of the 55 PRs in a macOS 27 VM (Swift 6.4.4), as part of VA-7's coverage run, 33 of
  them at their cutoff. For HTMLKit #211 and #215 SwiftPM refused the cutoff's pins and the build resolved without it. A 36th,
  swift-homomorphic-encryption #263, was stopped after 90 minutes, so its Linux run counts. The 35 count wherever both production
  arms built.
- **Linux runs** at 7e63622 stand in for 9 more, in a container (Swift 6.4.2, Ubuntu 24.04 arm64, 6 CPUs, 8 GB) with no
  host folder mounted. Of the 19 PRs with both runs, 18 have the same counts. ChaosTesting #1 differs, 21 of 21 rows
  against 16: seven of its tests pass at the head on macOS and fail there on Linux, and five of them read N4 or M9 on Linux instead of B1.
- **macOS records** give the other 6 building PRs: 5 count as 100 % (every hybrid gated, or a repaired base), and
  KMPObservableBridge #22 has an upper bound of 9.1 %, which is why the first two medians are ranges.
- **Older revid builds:** `revid classify` at 7e63622 gives the screen's classes on 54 of the 55. The exception,
  swift-interaction #2 (32 support-affected rows now unchanged), has a run.
- **Cross-check:** where a PR with a run also has an upper bound from the macOS records, the run is inside it.
- **An unreadable result format.** LiveAudioServer #5 pins swift-testing 0.99.0, whose event stream revid cannot read (version 0;
  SW-2 reads 6.3 and 6.4). All its rows are Indeterminate, and revid reran its tests 672 times, about 32 minutes, for nothing. Since E124
  such tests read INFRA and are not rerun; the rows stay Indeterminate.

**By reason (SM-5),** over the 41 buildable PRs with a run: 1,230 of 2,692 non-unchanged rows are Indeterminate.

| Reason | Rows | Of the Indeterminate rows | PRs |
|---|---|---|---|
| H1, manifest that cannot be compared (SW-9) | 884 | 71.9 % | 2 |
| H1, inherited package-level field change (SW-9) | 195 | 15.9 % | 3 |
| DNC(collateral) in a cell the rules read | 98 | 8.0 % | 10 |
| B1, broken base (EX-13) | 29 | 2.4 % | 3 |
| M8, API-forced edit | 17 | 1.4 % | 3 |
| Other (unreadable result format 2, no result in a production arm 2, selection-dependent 2, target declaration 1) | 7 | 0.6 % | 5 |

Rows are not independent. SQLite.swift #1377 (499) and swift-semantic-string #1 (385) hold every row of the first line.
Over all 44 PRs with a run, DNC(collateral) is 455 of 1,587 rows (28.7 %), 357 of them in HTMLKit #211 and #215, whose
cutoff was not applied on macOS, in the build record or in this run.

**Caveats.** One run per PR, on one machine. The SM-13 strata are not defined yet, so SM-5 is not reported per stratum.

**Reproduce:** the commands are in `Probes/CorpusProfile/README.md` (`va1/`). The runs need Docker and the network, and
execute third-party code in the container. Every PR's figure is in `Probes/CorpusProfile/results/va1-tuning-1.md`.

### Static class frequencies and firing-rate upper bounds (VA-3, §13.3)

| Class | Drawn PRs with the class | With it, sides both build | Rows | Rows per drawn PR |
|---|---|---|---|---|
| unchanged | 66 | 59 | 6,051 | 45.16 |
| support-affected | 30 | 27 | 3,204 | 23.91 |
| modified (structural 9, assertive 10, input 4, expectation-rerecorded 0 PRs) | 17 | 15 | 56 | 0.42 |
| new | 33 | 32 | 394 | 2.94 |
| dropped | 7 | 7 | 46 | 0.34 |
| silenced | 1 | 1 | 1 | 0.01 |

38 of the 134 drawn PRs have no test target at either revision.

**How the bound is computed.** A suspicious-or-above rule fires only on a row of the classes it reads,
and only in a PR where the arms it reads ran. For most rules that means both sides built. M9, N4, N5
and X5 read only head-production arms (under EX-13's B1 their R00 and R01 alternatives are removed), so
for them the head building is enough, which adds the 2 base-broken PRs. C2 needs no production diff, and
C4 needs a flip in a test, so they are bounded by PRs with no production path changed and PRs with a test
target. The share of drawn PRs in that population that have such a row is this sample's estimate of an
upper bound on the rule's per-PR firing rate.

**What N counts.** SM-1's minimum n (illustrative 20) counts findings. The table counts firing PRs
instead, since findings within one PR are not independent: one PR drops 38 of the 46 dropped rows, and
another has 499 support-affected rows. N is the number of drawn PRs needed for 20 firing PRs. `N (point)`
uses the estimate itself and `N (Wilson)` its Wilson upper limit. Each is a lower bound on N, and equals
it only if the rule fired on every such PR.

| Rules (level) | Classes read, population | Bound (drawn PRs) | N (point) | N (Wilson) |
|---|---|---|---|---|
| U2, U6, U8 (suspicious) | unchanged, support-affected; both build | 82 / 134, 61.2 % (≤ 69.0 %) | 33 | 29 |
| C4 (suspicious) | run-level; both build, has a test target | 85 / 134, 63.4 % (≤ 71.1 %) | 32 | 29 |
| C2 (suspicious) | run-level; both build, no production path changed | 40 / 134, 29.9 % (≤ 38.1 %) | 67 | 53 |
| N3 (raised), N4, N5 (suspicious) | new; both build (N4, N5: head builds) | 32 / 134, 23.9 % (≤ 31.8 %) | 84 | 63 |
| S3 (most-suspicious), S1 (suspicious) | support-affected; both build | 27 / 134, 20.1 % (≤ 27.7 %) | 100 | 73 |
| M9 (suspicious) | modified; head builds | 17 / 134, 12.7 % (≤ 19.4 %) | 158 | 104 |
| M2, M4, M6 (suspicious) | modified; both build | 15 / 134, 11.2 % (≤ 17.6 %) | 179 | 114 |
| X1 (most-suspicious), X1r (suspicious); X2, X3 (raised) | dropped, silenced; both build | 8 / 134, 6.0 % (≤ 11.3 %) | 335 | 177 |
| X5 (suspicious) | silenced; head builds | 1 / 134, 0.7 % (≤ 4.1 %) | 2,680 | 488 |

- **Answer (VA-3's sizing input).** For 20 firing PRs, an evaluation draw needs at least 180–340 drawn
  PRs for the X family (dropped or silenced rows), at least 500–2,700 for X5 (which rests on a single
  observed PR), and at least 100–180 for the M family. Rules that fire on only some PRs of their classes
  need proportionally more.
- **Oversampling.** §13.3's oversampling strata (dropped, silenced, modified, test-support, resource or
  snapshot, or test-declaration paths) hold 21 of 134 drawn PRs (15.7 %; Wilson 10.5–22.8 %). A draw
  stratified on them reaches the X and M families' minimum with far fewer PRs labelled.
- **Re-estimated at M1.** The M1 tool re-estimates these bounds on the tuning split before the M1
  evaluation draw is sized (§16 M0).

### VA-7's static share: PRs with any test change

A test change is a new, modified (including expectation-rerecorded), dropped or silenced row. The share is
reported with no threshold. VA-7 had one, > 50 % of PRs with no test change, and this draw exceeded it at 68.7 %.
The owner dropped it on 2026-12-26, **after** seeing the result; the reasons are in the PRD's revision notes.

| Population | With a test change | No test change |
|---|---|---|
| Drawn PRs | 42 / 134, 31.3 % (Wilson 24.1–39.6 %, cluster 22.2–40.5 %) | 92 / 134, 68.7 % (Wilson 60.4–75.9 %, cluster 59.5–77.8 %) |
| Drawn PRs with a test target | 42 / 96, 43.8 % (Wilson 34.3–53.7 %) | 54 / 96, 56.3 % (Wilson 46.3–65.7 %) |
| Buildable per §16 M0 | 36 / 98, 36.7 % (Wilson 27.9–46.6 %) | 62 / 98, 63.3 % |
| Drawn PRs that change package source, with a test target | 38 / 64, 59.4 % (Wilson 47.1–70.5 %) | 26 / 64, 40.6 % (Wilson 29.5–52.9 %) |
| Drawn PRs that change package source, any package | 38 / 79, 48.1 % (Wilson 37.4–58.9 %) | 41 / 79, 51.9 % (Wilson 41.1–62.6 %) |

- **Kinds of test change:** new 33, modified 17, dropped 7, silenced 1 (a PR can have several). 29 of
  the 56 repositories have at least one drawn PR that changes a test.
- **Answer (VA-7's reported share).** 68.7 % of drawn PRs have no test change. The dropped threshold was "> 50 % of
  PRs in the corpus have no test change", and both the Wilson interval (60.4–75.9 %) and the cluster interval lie
  wholly above it. Among PRs with a test target the share is 56.3 % (Wilson 46.3–65.7 %), consistent with 50 %.
- **Source-changing PRs.** A PR changes package source when `changed_paths` in `screen.json` counts a
  `production` path. This split was made on 2026-12-26, after the first figures were known. Of the 92 PRs with no
  test change, 51 change no package source as revid reads it: 28 with a test target and 23 without.
- **Three of those 51 do change package source**, by their landed diffs on GitHub; revid reads the files as `other`.
  - Ramiz69/CameraButton #1 and #2: the package's only target keeps its files directly in `Sources/`. SwiftPM builds
    that. revid did not read it, nor tests kept directly in `Tests/`, when tuning-1 was screened; it does since D26.
    The records and the figures here keep the old reading.
  - prebid/prebid-mobile-ios #1224: its manifest is not read statically, so the convention fallback applies, and its
    source is not under `Sources/`.

  Neither package has a test target, so 26 / 64 stands. Corrected by hand, the figure for any package is
  44 / 82, 53.7 % (Wilson 42.9–64.0 %), and 18 of the 82 source-changing PRs (22.0 %) are in packages with no test
  target. The PRs that do change a test were not checked this way.
- **No test target does not mean no tests.** optimizely/swift-sdk has tests that its `Package.swift` does not
  declare, and #604 and #669 change them. revid cannot run such tests, so these PRs count as no test change.
- **What follows.** VA-7 can now fail only on the discrimination share (< 25 %, illustrative, fixed at M0 exit), so
  the reposition, and VA-7's part in the TK-13 pull-forward (§16 M0), wait for it.
- **Not measured here: the discrimination share**, the threshold VA-7 keeps. It needs a throwaway classifier
  on a hand-adjudicated subsample.
- **Not measured here: the SM-13 strata.** Their changed-line coverage is measured below; the other cut is not chosen.

### Changed-line coverage (VA-7, WL-5, SM-13)

**In the median tuning PR the suite runs 81.2 % of the changed executable lines,** over the 40 PRs (22 repositories) that could be
measured on macOS. PRs differ widely: the quartiles are 38.3 % and 97.0 %. Coverage shows execution, not checking.

| Over the 40 measured PRs | |
|---|---|
| Median PR (95 % limits on the population's median) | 81.2 % (48.9–92.6 %) |
| Median of repository means | 78.0 % |
| PRs at 100 % / 80 to below 100 % / 50 to below 80 % | 9 / 11 / 6 |
| PRs above 0 and below 50 % / at 0 % | 12 / 2 |
| All changed lines pooled | 4,510 of 9,112, 49.5 % |
| Pooled without HTMLKit's three PRs | 3,591 of 4,843, 74.1 % |
| Median with the 4 incomplete PRs that have a changed line, between | 81.2 % and 89.4 % |

- **Quote the median, not the pooled figure.** HTMLKit's three PRs hold 47 % of the pooled lines.
- **By hunk it is lower:** 429 of the 1,395 changed hunks have an executed line, 30.8 % pooled.
- **The limits are probably too narrow.** They treat PRs as independent, and the 40 come from 22 repositories.
- **The population is a selection.** Of the 79 drawn PRs that change production code, 15 have no test target and 12 do not build on
  both sides without repair. The other 52 were run: 40 measured, 7 with no executable changed line (in 4 of them llvm-cov maps
  none of the changed files), 5 incomplete.
- **Incomplete:** two whose test run crashed (swift-dependency-updater #243, SwiftTube #16) and swift-homomorphic-encryption's
  three, stopped after 30 minutes in Swift Testing.
- **Platforms agree where both compile and run the changed code.** 16 PRs were measured on Linux too. 14 have the same counts, swift-semantic-string #1 differs by a few lines
  (894 of 923 against 897 of 927), and HTMLKit #222 differs wholly (707 against 0 of 1,257), since the suite that runs its
  deleted converter is skipped on Linux. Two more were measured on macOS only: swift-chess-neo #8 has 423 executable changed lines
  there and none on Linux, where its SwiftUI code is compiled out, and ChaosTesting #1's suite crashed on Linux. On Linux 26 of the
  51 PRs run do not build on both sides, 24 of them on a side the figure needs, so macOS counts.
- **What it gives SM-13.** Coverage varies widely between PRs. Whether it separates repositories, which SM-13's strata split, is not
  shown: 10 of the 22 have one measured PR, and several others span 30 to 90 points. The strata still need a chosen cut and, where
  measured, mutation scores. It says nothing on the discrimination share.
- **HTMLKit #211 and #215 ran without their cutoff,** since SwiftPM refused the cutoff's pins. They hold 3,012 of the 9,112 pooled
  lines, and Linux, where the cutoff held, gives the same counts.
- **Method.** Definitions, written before any figure was read except the platform rule (after Linux's figures, before any of
  macOS's), and scripts: `Probes/CorpusProfile/README.md` (`va7/`). Every PR:
  `Probes/CorpusProfile/results/va7-tuning-1.md`. One run per side, in a macOS 27 VM with no credentials.

### VA-9: randomised rows

- **(a)** No drawn PR adds or modifies a randomised row: 0 of 134 PRs (Wilson ≤ 2.8 %), 0 of 56
  repositories (Wilson ≤ 6.4 %). Whether a package has property tests is a property of the repository,
  so the repository-level bound is the honest one.
- **Prevalence.** None of the 56 screened packages has a randomised row, and none depends on a
  property-test library at the landed head. The 94 drawn repositories without a PR were not screened.
- **(d)** No PR adds a property-test library as a new test dependency: 0 of 134.
- **(b) and (c)** need the matrix's reruns.
- **(e)** No repository has a fuzz target: 0 of 56 (Wilson ≤ 6.4 %). `corpus screen` lists, per PR, the Swift
  files at the landed head that declare `@_cdecl("LLVMFuzzerTestOneInput")`, nested packages included
  (`fuzz_target_files_head`, `FuzzTargetScan`); every one of the 134 is empty. A wider check found nothing
  either: no file of any type names `LLVMFuzzerTestOneInput` at any clone's default-branch `HEAD`. Measured by
  re-screening tuning-1 at `795f5c8`, the commit that added the scan; the re-screen changed no other PR value
  and left `sheet.tsv` byte-identical, and in the header only `revid_commit` differs.
- **Answer (VA-9).** The point estimate meets VA-9's illustrative "randomised rows in < 5 % of PRs". The
  PR-level bound (2.8 %) also meets it, but the repository-level bound (6.4 %) does not exclude 5 %.
  The planted property-test fixtures (§13.3, E96) remain the only randomised-row evidence.

### The evaluation pool (§13.3)

- **Yield.** 0.893 PRs per drawn repository at k = 3. One pass over the evaluation split's 8,038
  repositories at k = 3 gives about 7,181 PRs, so a draw of N PRs takes about N ÷ 0.893 repositories:
  about 375 for the X family's 335.
- **Pool size.** Draws are disjoint by PR, not by repository (§13.3, E107), so a later draw can take a
  repository's PRs that are not yet drawn. The 375 repositories above are a floor for the X family. The drawn repositories hold 7.02 ordinary merged PRs each in
  the window, about 56,000 across the evaluation split.
- **The binding limit.** Labelling capacity, not the pool, limits the planned draws.

### Corpus build cost (tier 0; context, not NFR-15)

- **Per PR:** R00 + R11 arm time has a median of 39 s and a p90 of 245 s, 7.3 h in all, on the VM.
- **Load:** the 1/5/15-minute load was 68.1 / 25.8 / 10.1 before the batch (the guest had just built
  revid) and 1.8 / 3.6 / 4.0 after.
- **The maximum** is 5,453 s, apple/swift-homomorphic-encryption #291: about 2,500 s of EX-9 reruns in
  each of R00 and R11.
- **Not an NFR-15 figure:** this is tier 0, with no hybrids and no cold head-build reference. NFR-15's
  study is the next section.

## NFR-15: tier 2 against a cold head build + test (tuning-1)

NFR-15's M0 study: the PR-level Tier 2 wall-clock against a cold head `build + test`, on ≥ 10 repositories,
with a median and a p90. It was run twice:
- **the first run**, 28 PRs once each at `34cc4cd` on 2026-12-09, before E109. The method and "Figures of the first
  run" below are its record;
- **the rerun**, 27 of those PRs in two rounds at `fdb89ac` on 2026-12-15, with E109's keychain and #29's fast
  setup. Its figures are the current ones, and the Answers use them.

Probe and method: `Probes/CostStudy/nfr15/` (its README). Its `summarize.py` prints the first run's Figures table, every per-PR time, ratio and row count, the loads and the order split's
test-touching counts, in `Probes/CostStudy/results/nfr15.md` with the per-PR table. The first run's other figures
come from:
- the per-PR summaries' timing blocks (`<n>.json`, kept outside the repository): first test runs, EX-9
  reruns, EX-5 repeats, repair rounds, per-arm test times, E94's build count and resolution;
- `select.py`'s stderr: the eligible and dropped counts;
- splint's rerun under E109: `Probes/CostStudy/results/nfr15-e109.md` and `Probes/EnvProbe/Keychain/`;
- a hand recount: the inclusive rule's 24 repositories and the 4 of them with a different PR;
- five readings from the VM's logs or splint's rerun, marked where they appear: swift-homomorphic-encryption's
  199 s tests and its test helper, Wand's `DeviceLookup.swift`, splint's 1,053 s rerun and its TIMEOUT
  cells, the 0.18 s of splint's reference, IOS-BLE-Library's 30 XCTest cases.

```bash
python3 -I Probes/CostStudy/nfr15/select.py tuning-1 > Probes/CostStudy/nfr15/sample-tuning-1.tsv
Probes/CostStudy/nfr15/vm-run.sh Probes/CostStudy/nfr15/sample-tuning-1.tsv <clones> <scratch>/results
python3 -I Probes/CostStudy/nfr15/summarize.py Probes/CostStudy/nfr15/sample-tuning-1.tsv <scratch>/results > Probes/CostStudy/results/nfr15.md
```

- **The sample.** These tuning-1 PRs are eligible:
  - buildable per §16 M0;
  - with a test target;
  - touching ≤ 20 tests;
  - with a head that was not resolved under EX-10's cutoff, so the reference builds R11's pins.

  NFR-15 does not define "touching". This study counts new, modified, expectation-rerecorded, dropped
  and silenced rows, not support-affected ones. #16 gave both readings, and the Answers do too.

  That leaves 66 PRs from 28 repositories. The rest fail, by the first rule that applies: 30 not built,
  6 with the cutoff not applied, 19 with no test target, 4 with more than 20 touched tests, and 9 with
  the head resolved under the cutoff. One PR per repository is taken by SHA-256 rank, so the sample is
  28 PRs from every one of the 28 eligible repositories, which weights repositories, not PRs, equally.
  Which measurement runs first alternates from PR to PR.
- **The setup.** The same Tart VM as the tuning-1 build (6 CPUs, 10 GB, guest macOS 27.0 26A428, Xcode 27.0,
  Swift 6.4), with a release build of revid `34cc4cd`. It ran on 2026-12-09 from 17:36 to 21:48 UTC, one
  step at a time.
- **The two measurements**, timed from outside on Perl's `CLOCK_MONOTONIC`: revid as one process (its
  exports included), the reference as its build step plus its test step (its `git archive` export
  untimed). Both start
  from an empty build directory after a throwaway `swift package resolve` of the head, so SwiftPM's shared
  caches hold every dependency and no download is timed.
  - Tier 2 is `revid pr --tier 2` exactly as `corpus build` runs it, with `docs/corpus/revid.yml` and the
    merge day as EX-10's cutoff. It collects no coverage: revid has none yet (E94).
  - The reference is the head exported with `git archive`, then `swift build --build-tests` and
    `swift test --skip-build`, both with `--build-system swiftbuild` as revid builds. It is one plain test
    invocation (XCTest cases one at a time, Swift Testing in parallel), as a developer runs it, in the
    account's own environment. Failing tests are still timed (3 of the 27 PRs with a reference exit 1).
- **The load.** Before each of the two measurements (revid, and the reference at its build) the guest
  waited, for up to 180 s, until the 1-minute load was below 3. The load was 1.1–3.0 at revid's start and
  0.9–4.4 at the reference build's (4.4 once, the first PR after the boot, where the wait ran out). The
  reference's test step follows its build with no wait and started at 1.2–7.2 (3 or more in 13 of 28).
  Over all samples the load was 0.8–77: the boot, and the builds' own compile jobs.
- **Statistics.** As in Setup: median as `statistics.median`, p90 by nearest rank (at n = 27, the 25th
  smallest). One run per PR. One PR has only an upper bound (below); every statistic of Tier 2 ÷ cold head
  build + test counts it at that bound, and each one quoted is exact, since the bound sits below the
  order statistics it is made of. The cold reference in seconds and E94's head build+test ÷ cold
  reference use the 26 exact ratios only.

### Figures of the rerun (fdb89ac, two rounds)

- **The method** is the first run's: the same VM, clones, sample order, load wait and statistics. What differs:
  - **27 PRs, not 28.** swift-homomorphic-encryption #291 is left out: it took 2.7 of the first run's 4.2 hours
    and gives only an upper bound.
  - **Two rounds**, 2026-12-15 from 18:24 to 19:30 and from 19:32 to 20:37 UTC. In round 2 every PR's two
    measurements run in the opposite order. A PR's figure is the mean of its two ratios.
  - Wand #61 still has no ratio (its plain build fails), so n = 26, one PR from each of 26 repositories. The same
    three references exit 1 on failing tests.
- **The load** was 1.3–3.0 at the start of revid and of the reference build, except once: 3.8 at round 2's first
  revid run, where the 180 s wait ran out.
- **Where the figures come from.** The raw results are in `Probes/CostStudy/nfr15/rounds/`. `compare.py` prints the table's last
  column, its first three rows and each PR's two readings (`Probes/CostStudy/results/nfr15-rounds.md`).
  `summarize.py` prints the other per-round cells (`nfr15-round-1.md`, `nfr15-round-2.md`). Under "What crosses 3×"
  the whole-run and reference seconds are from `timings.tsv`, the seconds per arm from the `<n>.json` timing blocks.

| Figure | Round 1 | Round 2 | Both, each PR's mean |
|---|---|---|---|
| Tier 2 ÷ cold head build + test, median (n = 26) | 3.14× | 3.29× | **3.18×** |
| p90 | 4.82× | 5.33× | **5.07×** |
| At or below 3× / above 5× | 11 / 2 | 10 / 3 | 11 / 3 |
| PRs where a hybrid swapped a test tree (n = 11): median, p90 | 4.00×, 5.29× | 4.29×, 6.74× | 3.99×, 6.02× |
| PRs where none did (n = 15): median, p90 | 2.78×, 3.36× | 2.95×, 3.35× | 2.86×, 3.27× |
| PRs touching ≥ 1 test / none, median (n = 12 / 14) | 3.85× / 2.81× | 4.12× / 2.96× | 3.90× / 2.87× |
| Post hoc: ≤ 20 touched + support-affected rows (n = 19): median, p90 | 3.05×, 5.29× | 3.16×, 6.74× | 2.97×, 6.02× |
| E94's multiplier from the same reports (n = 27), median | 2.39× | 2.37× | 2.35× |
| Cold reference, seconds, median (n = 26) | 18.1 | 17.1 | |
| Tier 2, seconds, median (n = 27, Wand included) | 75 | 67 | |

- **Run-to-run spread.** A PR's ratio moved by a median 5.4 % between the rounds (p90 23 %, at most 27 %). 23 of
  the 26 PRs stayed on the same side of 3×, and 25 on the same side of 5×.
  - Most of that is the reference, the shorter of the two: its time moved by a median 7.7 %, revid's by 3.5 %.
  - Round 2 read higher on 20 of 26 PRs. Over all 26 the median change is +3.4 %: the references were faster (a
    median 6.5 %) by more than the revid runs were (2.5 %). The cause is not known.
  - The largest change, swift-mustache #85 (5.29× to 6.74×), is partly its flaky tests: EX-5 repeated 8 test
    processes in round 1 and 12 in round 2.
- **No order effect shows.** Each PR against itself, revid first ÷ reference first: median 1.013, above 1 on 15
  of 26 (sign test p = 0.56).
- **The draw of repositories matters more than the noise.** Resampling the 26 PRs gives a 95 % interval of
  2.88–3.73× for the median and 3.99–7.21× for the p90.
- **Leaving #291 out changes little.** Counted below the median, where its upper bounds (1.69× below, tightened
  in the SW-20 section) and the estimate below (about 2×) all put it, the median would be 3.17× and the p90 5.07× (n = 27).
- **Against the earlier runs.** The same 26 PRs read 3.09× and 4.91× in the first run, with splint as rerun under
  E109. Per test process, revid now takes a median 0.4 s more than at 34cc4cd (n = 25) and 3.9 s less than at
  387be53, before #29 (n = 14). So #29 removed most of what E109 had added.

### Figures of the first run (34cc4cd)

| Figure | Value |
|---|---|
| Tier 2 ÷ cold head build + test, all PRs with a ratio | **median 3.05×, p90 5.38×** (n = 27, 27 repositories, one an upper bound) |
| Exact ratios only | median 3.09×, p90 5.38× (n = 26) |
| At or below 3× / at or below 5× | 13 of 27 / 24 of 27 (21 inside the PRD's plausible 2–5×, 3 below 2×, 3 above 5×; the bounded PR counted at 1.69×) |
| Without the largest ratio (searlsco/splint #32) | median 3.01×, p90 4.65× (n = 26) |
| PRs where a hybrid swapped a test tree / none | median 4.35×, p90 6.62× (n = 11; 10 above 3×) / median 2.66×, p90 3.42× (n = 16; 4 above 3×) |
| PRs touching ≥ 1 test / none | median 4.08×, p90 6.62× (n = 12) / median 2.66×, p90 3.42× (n = 15) |
| Reference measured first / revid first (different PRs) | median 2.86× (n = 14) / 3.23× (n = 13) |
| Post hoc: ≤ 20 touched + support-affected rows | median 2.87×, p90 4.65× (n = 20) |
| E94's multiplier from the same reports (R11's own resolution + build + tests) | median 2.46×, p90 6.68× (n = 28); 2.45× on the 26 PRs with an exact ratio |
| E94's head build+test ÷ cold reference | median 1.17 (0.46–12.07; above 1 in 22 of 26; n = 26, exact ratios only) |
| Cold reference, seconds | median 18.3 s (11.2–159.6; n = 26, exact ratios only; swift-homomorphic-encryption #291's capped reference is at least 3,673 s) |
| Tier 2, seconds | median 75 s; 2.7 h for all 28 |
| revid wall-clock beyond the report's `total_seconds` (process start, configuration load, the workspaces' removal, JSON output; E94) | median 1.9 s, at most 5.9 s |

- **Bounded:** apple/swift-homomorphic-encryption #291 has no exact ratio.
  - Its reference test hit the 1-hour cap. From the VM's log: its Swift Testing tests reported up to
    199 s each, and the test helper was on one core when inspected (the follow-up measured up to 8,081 s).
  - Its Tier 2 run took 6,202 s. Each pure arm's first Swift Testing run stopped at about 130 s and was
    followed by 57 and 62 EX-9 reruns (2,827 s and 2,911 s).
  - That fits tests that run past the default 120 s watchdog without progress (SW-20) being stopped
    and read TIMEOUT. The package has no property tests, and at about 50 s a rerun most reruns were not
    timeouts. The report's cells were not kept, so this is an inference. If it holds, the 6,202 s is a
    run in which passing tests were stopped, not a full Tier 2 run.
  - Measured since ("SW-20's watchdog on a real package"): it holds. Six passing tests read TIMEOUT per
    pure arm, the longest taking 8,081 s alone in debug.
  - The capped reference's test helper may also have outlived the cap into this revid run (the cap then
    signalled one process group; fixed in guest.sh since). That could only lengthen revid's time.
  - So the measured run's ratio is at most 6,202 ÷ (73 + 3,600) = 1.69×, and every statistic counts it
    there. That bounds the run as measured, not a run without stopped tests. In such a run each pure arm
    would run the whole suite, which the plain `swift test` did not finish in 3,600 s, so its ratio would
    be about 2× (each arm at least as long as the capped reference test, plus about 200 s of builds,
    exports and analysis).
  - Either value is below every median and p90 above and within 3×, so neither changes them. It is
    counted among the 13 within 3× (12 of the 26 exact ratios are), and among the 3 below 2×, where a run
    without stopped tests would put it at about 2×.
- **Excluded:** The-Wand/Wand #61 has no reference. From the VM's log: its head's
  `Tests/Lab/DeviceLookup.swift` uses camera APIs that are unavailable on macOS. revid builds it only by
  emptying two test files on each side (EX-4; `build.json` names `Tests/Lab/Control.swift`), and a plain
  `swift build --build-tests` fails. Its revid run took 206 s.
- **The outlier:** searlsco/splint #32 measures 91×: 1,032 s against an 11.3 s reference. A rerun in the
  VM with the report kept reproduced it (1,053 s).
  - Three Keychain tests (`CredentialTests`: `SecItemAdd` / `SecItemCopyMatching` on the file-based
    keychain) block under revid's test environment and are stopped by the 120 s watchdog as TIMEOUT, in
    both R00 and R11 (from the rerun's report). The cause is the per-arm `HOME`, where #15 found no
    default keychain (-25307): run with one difference at a time, the tests block with only `HOME`
    redirected and pass with only E15's stripped environment or only E16's new session
    (`Probes/EnvProbe/Keychain/`).
  - In the measured run each pure arm paid its first test run (124 s) plus its EX-9 reruns: 6 in R00
    (373 s) and 5 in R11 (371 s).
  - The same 115 tests pass in 0.18 s in the account's own environment (the reference's log).
  - It is §12.6's "interaction allowed" case on a real package. Whether a dialog is behind it is not
    known: the VM ran without graphics.
  - Fixed by E109, which gives each test process's home an empty keychain of its own as its default.
    Rerun under the same protocol with that revid: 57.4 s against an 11.7 s reference, 4.91×, with no
    EX-9 rerun. With that rerun in place of the 91× (`Probes/CostStudy/results/nfr15-e109.md`) the
    median is still 3.05× and the p90 is 4.91× (n = 27); 25 of 27 are at or below 5×.
- **The other end:** nordicsemi/IOS-BLE-Library #25 measures 1.03×. From the VM's log: its plain
  `swift test` ran its 30 XCTest cases one at a time in 74 s, where revid's `--parallel` XCTest run took
  23 s per pure arm.

### Answers

- **NFR-15** (≤ 3× for PRs touching ≤ 20 tests, as it stood when measured): **not met on this sample.** The owner raised the
  limit on 2026-12-29, after this result, to a median of at most 4× and a p90 of at most 6×. **The sample is within both** (3.18× and
  5.07×), without coverage. The points below read the old limit.
  - The p90 is 5.07× (4.82× and 5.33× in the two rounds), and 15 of 26 PRs are above 3×.
  - The median is above 3× in both rounds (3.14× and 3.29×) and in their mean (3.18×). That settles these PRs, not
    the population: 3× lies inside the interval that resampling the repositories gives (2.88–3.73×).
  - Under #16's second reading of the scope (support-affected rows count as touched; a post-hoc subset of 19 of the
    26; drawing by that rule would leave 24 repositories and pick a different PR in 4 of them) the median is on the
    line: 3.05× and 3.16× in the two rounds, 2.97× on each PR's mean. The p90 is still missed (5.29×, 6.74×, 6.02×).
  - These are plain Tier 2 figures. NFR-15 leaves out only SW-23's held-coverage mode, so SW-22/SW-23's
    default coverage falls inside its budget, and no revid build collects it yet. On #16's nine PRs it
    raised the median from 4.40× to 4.66× in place, and to 6.52× with SW-22's separate instrumented build; on 12
    corpus PRs (#16's corpus section) from 2.65× to 3.12× and 4.72×, against E94's head build+test (the median
    PR there gains 0.08× in place; the 3.12× is one PR crossing a gap between two groups).
    So these ratios read low for NFR-15 as written.
- **What crosses 3×.**
  - Hybrids, for the most part: all 11 PRs where a hybrid swapped a test tree are above 3× in both rounds, with a
    median of 3.99×. That counts the selection runs, rebuilds and EX-5 repeats a swap brings.
  - Fixed cost in small packages for the rest. The 15 PRs with no swap have a median of 2.86× and a p90 of 3.27×.
    Four have a mean above 3×: ChaosTesting #1 (3.00×, just over), swift-interaction #3 (3.19×),
    swift-generic-color #7 (3.27×) and SQLite.swift #1354 (4.28×). SwiftABNF #6 and TextDiffing #2 are above it in
    one round.
    - Every one of those readings above 3× has a cold reference under 14 s. Every no-swap reading with a longer
      reference is below 3×.
    - There revid's fixed costs weigh most: a cold build in each pure arm (R00's and R11's together are 2.0× to
      2.6× the plain build), a `swift test` per arm, classification and findings.
    - SQLite.swift adds the `--parallel` process model: its XCTest run took about 10 s per pure arm, where the plain
      serial run took about 1 s. At the plain run's test time it would read 2.9×.
  - The three above 5×:
    - swift-sion #11 (7.21×) runs both hybrids (about 27 s together, with 5 s of EX-5 repeats), rebuilds both pure
      arms (8–9 s) and repeats R11 (5 s), against a 12 s reference;
    - swift-mustache #85 (6.02×) spends 21 s and 30 s of its 75 s and 83 s on EX-5 repeats of flaky tests. Without
      them it would read 3.8× and 4.3×;
    - CombineExt #168 (5.07×, the p90 PR) runs both hybrids, about 22 s together.
- **Revision.**
  - The decision is the PRD's (§16 M0: "NFR-15 confirmed or revised"). **Decided 2026-12-29:** median ≤ 4×, p90 ≤ 6×. The
    resampling interval of the p90 (3.99–7.21×) holds 6×, so this sample does not show that the population meets it.
  - **A 3× bound** holds at no p90. At the median it does not hold for all 26 PRs, but it does for those
    with no swapped hybrid (2.86×, n = 15) and for those touching no test (2.87×, n = 14).
  - **A 5× bound at the p90 is on the line:** round 1 is inside it, round 2 outside, the mean 5.07×. On these PRs the
    p90 is within 5.5× in both rounds, but the resampling interval reaches 7.21×, so 26 repositories do not pin
    it down.
  - Any bound needs restating once coverage ships.
  - What this replaces: at 387be53, with the slow keychain setup, the estimate was a median of 3.25× and a p90 of
    5.76× (VA-8 section).
- **VA-2** (Tier 2 opt-in if the median exceeds 5× a head build+test even with caching): **not triggered
  for plain Tier 2.** The median is 3.18× against the cold reference and 2.35× against E94's own head
  build+test. With coverage, #16's SW-22 question (a second cold build per side) still stands.
- **E94's multiplier is no proxy for NFR-15 near the line.** The figures in this bullet are the first run's. The rerun
  agrees: 2.39× and 2.34× on the 26 PRs, on the other side of 3× from the cold ratio for 7 and 9 of them.
  - E94's head build+test also starts from an empty build directory with the same fetched caches, so it
    is cold in this study's sense. But it is a median 1.17× the plain reference, above it in 22 of 26
    PRs.
  - Its build counts two `swift build` processes (the build and the `--show-bin-path` query), its tests
    run under revid's environment, and on the 11 PRs with no committed `Package.resolved` its resolution
    adds about 1 s (0.77–1.13 s).
  - So the multiplier a report prints reads low: 2.45× against 3.09× on the same 26 PRs, on opposite
    sides of 3× for 7 of them. Where the test environment or the test invocation differs, the gap is
    wider and goes either way: low for splint (7.54 against 91×; before E109 its Keychain tests timed out
    only under revid's environment), high for IOS-BLE-Library (2.18 against 1.03×, where revid's `--parallel`
    XCTest run beats the serial reference).
  - For VA-2's 5× line the two agree.
- **#16's 4.40×** (n = 9, hand-picked PRs from the real-repository run) and this sample's E94 median of
  2.46× in the first run (n = 28, random PRs) are not like for like. They differ in:
  - the population: hand-picked PRs of ten well-known packages against a random draw;
  - revid: `30354c6` and the v3 reports, before E101–E108, against `34cc4cd` here;
  - the machine and load: the shared host (#16's step samples: median 4.1 and 8.3 in its two rounds,
    at most 34.1), against a 6-CPU VM (median 2.7 over all samples, 77 at the boot; 1.1–3.0 at revid's
    start).

  This sample does not single out package size: its small packages read higher, not lower.

### Caveats

- Two rounds, back to back on one 6-CPU VM and one revid binary. They show run-to-run spread on that machine, not
  between machines or toolchains.
- The first run has one reading per PR, and its order split compares different PRs. The rerun's order figure
  replaces it.
- Of the 66 eligible PRs, 28 are measured (one per repository; 27 in the rerun). These are not in the frame:
  - repositories whose every PR resolves under the cutoff, or touches more than 20 tests;
  - the 36 unbuildable PRs;
  - a PR whose head needs EX-4 repair (Wand), which has no plain reference.
- The reference runs XCTest cases one at a time, while revid runs them `--parallel` (one process per
  test). Which is faster depends on the package. In the first run, on the 12 XCTest-only PRs, revid's XCTest run per pure
  arm was shorter than the reference's whole test step on 2 (IOS-BLE-Library 23 s against 74 s,
  swift-dependency-updater 13 s against 21 s) and longer on 10 (SQLite.swift 9.2 s against 1.1 s,
  MountebankSwift 8.5 s against 2.1 s). So a developer who runs `--parallel` would get a shorter
  reference and a higher ratio where some tests are slow, and a longer reference and a lower ratio where
  there are many fast ones.
- Tier 2 ran with `docs/corpus/revid.yml`, which sets no keys: profile defaults throughout, including the
  120 s watchdog. A repository's own `.revid.yml` is not read.

## VA-8: the commit sweep against the PR-level tier 2 run

VA-8 keeps commit review a drill-down if the sweep (CM-18) on a median curated PR costs more than 2× the PR-level
Tier 2 run, or if fewer than 20 % of PRs are curated (both illustrative). This section measures the cost on tuning-1,
and the share of PRs with at least 2 buildable commits. It does not say which PRs are curated: that takes blind
labellers.

Probe, method and raw results: `Probes/CostStudy/sweep/` (its README). Its `summarize.py` prints the Figures table
and the per-PR table in `Probes/CostStudy/results/va8.md`.

- **revid has no sweep yet**, so the sweep is reconstructed for each PR from:
  - the commit before the PR's first (the anchor), built cold and tested;
  - each commit checked out over it, built incrementally and tested, as the sweep's pure arms would be;
  - the hybrids, EX-5 repeats and EX-9 reruns of a separate `revid pr` on each commit that needs them;
  - revid's own analysis per commit, and its own time around each test process (5.1 s, below) and each build (1.6 s
    for the cold one, 0.7 s for the others), which the script's plain `swift test` and `swift build` do not spend.
- **The sample.** Of the 134 drawn PRs:
  - 65 have fewer than 2 commits to review after folding fixups and leaving out base-advance merges (CM-4, CM-5);
  - 19 have 2 or more, but neither landed side builds here. They were not walked;
  - 50 were walked commit by commit. 33 of them, from 20 repositories, got the full cost measurement.
  - The other 17 were only built: 7 have no test target, 3 need compile repair (one of them, The-Wand #61, also has
    24 commits), 3 did not resolve under EX-10's cutoff, 2 have one broken landed side, and 2 more have more than
    CM-18's 15 commits.
- **The setup.** The tuning-1 VM (6 CPUs, 10 GB, guest macOS 27.0 26A428, Swift 6.4), revid's release build of
  387be53, 2026-12-15 from 10:40 to 15:48 UTC. Every PR-level run and every commit window started at a 1-minute load
  below 3. Which came first, the PR-level run or the walk, alternated, except where the walk needed revid's pins.
- **Statistics** as in Setup. One run per PR.

### Figures

| Figure | Value |
|---|---|
| Sweep ÷ PR-level Tier 2 | **median 1.13×, p90 2.15×**, range 0.85–9.32× (n = 33) |
| One PR per repository | median 1.07×, p90 1.88× (n = 20) |
| Above 2× | 5 of 33 |
| 2 / 3 buildable commits | median 1.02× (0.85–1.83×, n = 15) / 1.18× (0.96–9.32×, n = 8) |
| 4–6 / 7–9 buildable commits | median 1.64× (0.96–2.15×, n = 8) / 2.04× and 4.13× (n = 2) |
| With / without EX-5 repeats in the sweep | median 1.83× (1.08–9.32×, n = 8) / 1.11× (0.85–2.15×, n = 25) |
| Both views ÷ PR-level Tier 2: the sweep, the PR's own hybrids, repeats and analysis, and its base arm where a base-advance merge moved it (4 PRs) | median 1.57×, p90 2.75×, range 0.94–9.34×; above 2× on 9 of 33 |
| All 33 sweeps ÷ all 33 PR-level runs, in seconds | 7,015 ÷ 3,899 = 1.80× |
| One more commit's build and tests, as walked | median 6.6 s, p90 12.3 s (per-PR means, n = 33) |
| One more commit before any hybrids or repeats: the same, with revid's time around them and its analysis | median 15.3 s, p90 24.7 s (per-PR means, n = 33) |
| Incremental build ÷ the anchor's cold build | median 0.16×, p90 0.37× (n = 112 commits) |
| revid's time around a test process / a cold build, beyond the walk's | median 5.1 s, p90 5.6 s (n = 71 pairs) / median 1.6 s (n = 29) |
| Sweep as walked, without either / without the time around test processes on both sides | median 0.90×, p90 1.75× / 1.05×, 1.78× |
| PRs with ≥ 2 buildable commits | 50 of 134 (37.3 %; Wilson 29.6–45.7 %); 47 counting only commits whose tests build too |

- **Why a short sweep costs no more than one PR-level run.** The PR-level run builds two trees cold. The sweep builds
  one, and each further commit's build is a median 0.16× of that. With 2 commits the two about cancel out.
- **Where the time goes.**
  - On the median PR the pure arms are 64 % of the sweep, and hybrids and repeats 27 %. Hybrids and repeats are more
    than half on 8 of the 33 PRs, and 12 PRs have none.
  - Over all 33 PRs' seconds together, repeats are 31 % and hybrids 20 %, but two PRs (MountebankSwift #90 and PureSQL
    #13) hold 71 % of the repeats. The pure arms are 44 %: the anchor 15 %, the commits' builds 8 % and tests 6 %, and
    revid's time around builds and tests 15 %. Analysis and the runs' unattributed time are 5 %.
- **The five above 2×**: the first and third because of repeats, PureSQL #13 because of repeats and hybrids, the last two
  because of their length:
  - MountebankSwift #90 (3 commits, 9.32×). 13 of its tests fail before and after the PR. Its last commit changes one
    dependency's pinned version in `Package.swift`. That makes all 146 tests support-affected and is no field SW-9
    gates on, so its window runs all four arms, and EX-5 repeats those 13 tests twice in each: 104 processes, 910 s.
    The PR-level run had no hybrids, because an earlier commit's manifest change gates them (SW-9). Without the
    repeats the ratio would be 1.85×.
  - PureSQL #13 (9 commits, 7 of them moving rows, 4.13×): 504 s of hybrids over its 7 windows and 612 s of repeats,
    506 s of them on one commit. Without the repeats the ratio would still be 2.35×.
  - swift-mustache #85 (3 commits, 2.44×): 178 s of repeats. The repository has flaky tests, which EX-5 repeats in any
    window where they read differently at the two ends, whatever the commit touched.
  - FloconSwift #7 (6 commits, 2.15×): no repeats. Two of its commits do not build.
  - MountebankSwift #44 (7 commits, 2.04×): no hybrids and no repeats.
- **Repeats are charged in full.** Adjacent windows share an arm, and the PRD does not say whether they share its
  repeats. Sharing them all would change three PRs (swift-mustache #74 1.88 → 1.49×, #85 2.44 → 2.21×, PureSQL #13
  4.13 → 4.09×) and neither the median nor the p90.

### Answers

- **VA-8's cost threshold (2×): not crossed by these PRs as a group**, at a median of 1.13×. The threshold is about
  curated PRs, and those are not known yet. But only 5 of the 33 are above 2×, so any 11 or more of them have a median
  at or below 2×. Counting SwiftTube #16 too, just under the line at 1.98×, that becomes any 13 or more.
  - So on these PRs the cost can fail VA-8 only if few of them are curated.
  - It says nothing about curated PRs among those with no cost figure: the 17 only built and the 19 not walked.
- **VA-8's share threshold (20 % of PRs curated): open.** 27 of the 134 PRs would have to be curated. At most 50 can
  be shown to qualify here, and at most 69 if the 19 with broken landed sides were buildable.
- **NFR-18 (the sweep's cost grows with the commits): yes.** One more commit adds a median of about 15 s before any
  hybrids or repeats, including 5.1 s around each test process (five of the PRs run two per commit) and about 2.7 s of
  analysis. One commit that moves rows can add minutes. On 19 of the 33 PRs the commits' own arms and analysis cost
  more than all hybrids and repeats, on 14 less.
- **CM-18's sweep limit (illustrative: 15 commits) is not tested.** The longest costed history has 9 commits.

### The keychain setup, and what it does to NFR-15

revid's time around a test process is 5.1 s longer than the same `swift test` run by a script. `setup/` timed the
cause on its own at 387be53: E109's five `security` commands took 0.07 s in one shell and a median 3.5 s when each ran
under `SupervisedProcess`. In real `revid pr` runs they took 4.45 s (4.05–4.92 s, n = 15). This replaces E109's first
figure of about 80 ms, which was measured without the supervision.

**Fixed since (#29):** one supervised script runs all five. On the same four PRs the setup takes a median 0.80 s
(0.60–1.01 s, n = 18), and revid's test phases are 3.7 s shorter per process (3.2–4.3 s, n = 13). Every VA-8 figure in
this section is from before the fix.

The NFR-15 study ran before E109. 14 of its 28 PRs were timed again here, in the same VM configuration. Without
splint #32, whose Keychain tests E109 fixed:

- Tier 2 took a median 4.5 s more per test process (n = 13);
- Tier 2 ÷ a cold head build + test went from a median 3.13× to 3.84× and from a p90 of 4.50× to 5.76× on these 13
  PRs, with 3 above 5× where none were, against the reference times of the NFR-15 run
  (`Probes/CostStudy/sweep/results/nfr15-overlap.md`).

So the NFR-15 section's first-run figures read low for revid at 387be53. #29 took most of the setup's time out again:
the NFR-15 rerun at fdb89ac took a median 3.9 s less per test process than here (n = 14). On the 13 PRs above it reads a
median 3.17× and a p90 of 5.07×. VA-2's threshold (a median above 5×) is not reached in any of the runs. The runs at
34cc4cd and 387be53 differ in other commits too (E110, E111, D25), and each is one run, so the whole rise is not
necessarily E109's.

### Caveats

- The sweep is a reconstruction. Its hybrids come from runs that start from cold workspaces. A built-in sweep would
  swap test trees in its incremental workspace and could be cheaper or dearer.
- revid's time around test processes and builds is three study-wide medians, not each PR's own figure. The 0.7 s for an
  incremental build is a supervised `/usr/bin/true`, not a measured build.
- swift-openapi-hummingbird #27 has no `Package.resolved`, and its first commit changes the manifest. The walk copied
  the pins revid had resolved, so the sweep is charged R11's 38 s resolution from the PR-level run instead,
  once. The per-commit figures leave it out.
- One run per PR, so run-to-run spread is not measured. Flaky tests change how much EX-5 repeats from run to run.
- 23 of the 33 PRs have 2 or 3 buildable commits, so the overall median mostly describes short histories.
- 33 PRs come from 20 repositories. One PR per repository gives a similar median (1.07×).
- No coverage: neither side collects it yet (E94, #16).
- Buildable means buildable on this toolchain, today. A commit that built when it was written may not build here.
- `docs/corpus/revid.yml` sets no keys, so every run used the profile defaults, including EX-5's 3 runs.

## SW-20's watchdog on a real package (swift-homomorphic-encryption #291)

Follow-up to the NFR-15 study's bounded PR. Probe: `Probes/CostStudy/watchdog/` (README, `vm.sh`, `guest.sh`,
`guest2.sh`, `guest3.sh`, `analyse.py`, `stream-grow.sh`); generated results: `Probes/CostStudy/results/watchdog-291.md`,
`watchdog-291-e110.md` and `watchdog-291-e111.md`. In the Tart VM (6 CPUs, 10 GB, Swift 6.4), round 1 at cb34850
(each rerun names its own tree), with the study's protocol (`docs/corpus/revid.yml`,
profile defaults, the 2026-03-06 cutoff). One run of each step.

**revid's report** (`revid pr --tier 2`, 6,106 s; the study's run took 6,202 s):

| Arm | Cells | EX-9 reruns |
|---|---|---|
| R00 | PASS 196, TIMEOUT 6, UNATTRIBUTED 32 | 65 processes, 2,912 s (60 tests rerun alone) |
| R11 | PASS 194, TIMEOUT 6, UNATTRIBUTED 34 | 57 processes, 2,775 s (53 alone) |
| R01, R10 | NOT-MEANINGFUL 234 (no row is meaningful there, EX-2) | none |

- Each pure arm's first Swift Testing run took 133 s; reruns were 93 % of the arm. Both arms warn that
  the UNATTRIBUTED tests "still had no outcome after EX-9's reruns". E94's head build+test reads 200 s
  (multiplier 30.5).
- **The six TIMEOUT tests pass.** The same six in both arms, each stopped while running alone. Run in debug
  with no watchdog (round 2: one `swift test`, a helper per target in turn, two tests at a time, each on one core) they all passed:
  `MatrixMultiplicationTests/matrixMulLargeDimensions()` 8,081 s, `HeAPITests/bfvUInt64()` 812 s,
  `IndexPirTests/indexPir()` 547 s, `HeAPITests/bfvUInt32()` 330 s,
  `KeywordPirTests/keywordPirMulPirLargeParameters()` 239 s, `CiphertextMatrixTests/extractDenseRow()` 218 s.
  None is parameterised, so none records an event between its start and its end. A plain debug run of the
  whole head (round 1) was still running at its 2-hour cap, its helper on one core from about 420 s on.
- **Upstream runs these tests in release.** Its README says to run `swift test -c release` and warns that tests
  "will be slow in debug mode"; its CI runs `swift test --configuration release`. revid builds debug, the
  SwiftPM default; the PRD names no configuration. A release run in the VM failed: the build failed in
  `PrivateInformationRetrievalTests` under `-O -whole-module-optimization`, and in the test step that followed seven
  of the eight test targets' helpers could not open their bundles and exited on signal 5 (the eighth,
  `HomomorphicEncryptionExtrasTests`, ran its one test, which passed). Not investigated, so there is no release figure.

**What revid's watchdog sees of a Swift Testing run** (`stream-grow.sh`, the probe's own two-target package,
on the host). E16 counts as activity the log growing, the event-stream file growing ("SwiftPM writes it as
tests end"), and the session's set of processes changing. Under `--build-system swiftbuild`, the build system
revid passes (`SwiftWorkspace.buildSystem`) and SwiftPM 6.4's default:
- the `--event-stream-output-path` file does not exist until `swift test` exits, and the console log stays at
  0 bytes until then (26 s in the probe);
- meanwhile each test target's events go to `$TMPDIR/swiftpm-test-output-.XXXXXX/event-stream-N-<target>.jsonl`,
  which grew at 3, 10, 11 and 18 s. SwiftPM follows `TMPDIR`, and revid gives each test process a fresh one
  (E15);
- test targets run in one helper process each, one after another (the helper changed at 2 and 10 s).
So during a Swift Testing run the only activity revid sees is a helper starting or exiting. The 120 s
limit then bounds each test target's whole run, not a silence between test events. That is a profile
defect: E16 makes the watchdog fire after 120 s without activity, and EX-9 asks for a per-test watchdog;
under swiftbuild the limit applies to each test target's whole run instead. It also explains why round 1's plain stream was never written. XCTest
is not affected: under `--parallel` each test is a process. Fixed by E110: the watchdog also counts the growth of the
per-target streams under the test process's `TMPDIR`.

**The rerun with E110** (`guest.sh revid-only` at E110's working tree, same protocol and VM; generated results:
`Probes/CostStudy/results/watchdog-291-e110.md`):

| | Round 1 (cb34850) | With E110 |
|---|---|---|
| R00 cells | PASS 196, TIMEOUT 6, UNATTRIBUTED 32 | PASS 210, TIMEOUT 6, UNATTRIBUTED 18 |
| R11 cells | PASS 194, TIMEOUT 6, UNATTRIBUTED 34 | PASS 215, TIMEOUT 4, FLAKY 2, UNATTRIBUTED 13 |
| First Swift Testing run, R00 / R11 | 133 s / 133 s | 411 s / 512 s |
| EX-9 reruns, R00 | 65 processes, 2,912 s (60 tests alone) | 34 processes, 2,246 s (32 alone) |
| EX-9 reruns, R11 | 57 processes, 2,775 s (53 alone) | 37 processes, 2,361 s (35 alone) |
| EX-5 repeats | none | 4 processes per arm, about 518 s each arm |
| Indeterminate rows | 39 | 20 |
| `revid pr` | 6,106 s | 6,722 s |
| E94's head build+test (multiplier) | 200 s (30.5) | 582 s (11.55) |

- E110 does what it was meant to: each pure arm's first run now goes on while its tests end, fewer tests run alone
  (60 → 32, 53 → 35), and 14 (R00) and 21 (R11) more cells have an outcome. Every R00 and R11 cell that was PASS stayed PASS.
- The run took 10 % longer: the first runs are longer, and two rows drew EX-5 repeats; the reruns took 666 and
  413 s less. E94's head build+test grew with R11's own first run, which is why its multiplier fell.
- **Two borderline TIMEOUTs.** `KeywordPirTests/keywordPirMulPirLargeParameters()` and
  `CiphertextMatrixTests/extractDenseRow()` (239 s and 218 s in round 2, each beside a slower test on a core of its
  own) read TIMEOUT in R00 and FLAKY(2/3) in R11: each was stopped in two runs alone and passed in a third, which
  the report does not show as alone. The four repeats per arm took about 130 s each, the watchdog's limit plus the
  start. A pass beside other tests fits E110, which counts their stream growth as activity: a silent test goes on
  while its neighbours' events keep the watchdog from firing. Those FLAKY cells come from the watchdog's fixed limit,
  not from the tests (SW-20's question).

**The UNATTRIBUTED cells left (cause reproduced; on #291 inferred).** The same 13 tests in both arms, 5 of
`ApplicationProtobufTests`'s 16 and 8 of `HomomorphicEncryptionProtobufTests`'s 9, plus 5 of the 7
`HomomorphicEncryptionTests.SerializationTests` in R00; all 18 were UNATTRIBUTED in round 1 too. They are not slow
(measured): round 3 (`guest3.sh`, debug, no watchdog) ran the 18 together in 199 s, the longest gap between two
events 24 s, and each alone in 0.6–43 s. The likely cause is how E16 stops a run. The watchdog kills the command's
descendants, not `swift test`, which writes the merged channel file at its exit if that comes within E16's 30 s
grace period. SwiftPM then starts each remaining test target's helper in turn, and the watchdog kills each one at
its next scan of the session (every 1 s). Tests a helper started before that kill are recorded as started and
never ended, so E101 reads them as running when the run was stopped; the helper's other tests return to the pool.
A fresh one becomes a suspect and runs alone (a wasted rerun); one that already ran alone is set aside,
UNATTRIBUTED, so a test ends this way after being caught in two stopped runs. Reproduced through revid's own
pipeline on a probe package on the host (tier 0, a 5 s watchdog): one target of two serialized tests silent for
8 s, which SwiftPM runs first, and one of four 1 s tests. The four quick tests read UNATTRIBUTED in both arms, and
6 tests ran alone rather than 2; with the quick target run first, all six cells had outcomes and 2 ran alone.
SwiftPM ran that package's targets, and round 3's three, in reverse order of name. On #291 that puts
`HomomorphicEncryptionTests` after the targets holding `indexPir()`, `keywordPirMulPirLargeParameters()`,
`extractDenseRow()` and `matrixMulLargeDimensions()`, and the two protobuf targets after every target with a slow
test. A slow test in a later target often had not started when its helper was killed, so it stays in the pool and
stops the next pool run in turn. That fits all 18, but the E110 rerun kept no per-run streams, so on #291 the path is
inferred: the report's warning is the same for a test set aside after running alone and for one missing from a
finished run. Fixed by E111; the E111 rerun below measures it.

**The rerun with E111** (`guest.sh revid-only` at a temporary commit of E111's working tree, 34272a0, same protocol
and VM; generated results: `Probes/CostStudy/results/watchdog-291-e111.md`):

| | Round 1 (cb34850) | With E110 | With E111 |
|---|---|---|---|
| R00 cells | PASS 196, TIMEOUT 6, UNATTRIBUTED 32 | PASS 210, TIMEOUT 6, UNATTRIBUTED 18 | PASS 228, TIMEOUT 6 |
| R11 cells | PASS 194, TIMEOUT 6, UNATTRIBUTED 34 | PASS 215, TIMEOUT 4, FLAKY 2, UNATTRIBUTED 13 | PASS 228, TIMEOUT 5, FLAKY 1 |
| First Swift Testing run, R00 / R11 | 133 s / 133 s | 411 s / 512 s | 395 s / 522 s |
| EX-9 reruns, R00 | 65 processes, 2,912 s (60 tests alone) | 34 processes, 2,246 s (32 alone) | 9 processes, 1,897 s (6 alone) |
| EX-9 reruns, R11 | 57 processes, 2,775 s (53 alone) | 37 processes, 2,361 s (35 alone) | 8 processes, 1,841 s (5 alone) |
| EX-5 repeats | none | 4 processes per arm, about 518 s each arm | 2 processes per arm, about 258 s each arm |
| Indeterminate rows | 39 | 20 | 1 |
| `revid pr` | 6,106 s | 6,722 s | 5,331 s |
| E94's head build+test (multiplier) | 200 s (30.5) | 582 s (11.55) | 597 s (8.93) |

- No cell is UNATTRIBUTED, and neither arm warns. The 18 R00 and 13 R11 tests E110 left UNATTRIBUTED all read PASS,
  which fits the inferred cause, though this run, like the last, kept no per-run streams. Every R00 and R11 cell
  that was PASS with E110 stayed PASS. 26 and 30 fewer tests ran alone, 25 and 29 fewer rerun processes, and the
  run took 21 % less than with E110 and 13 % less than round 1.
- The six slow tests read as before in R00: TIMEOUT, stopped alone. In R11 five do. `extractDenseRow()` again reads
  FLAKY(2/3), the one Indeterminate row (gate) and the one row that drew EX-5 repeats: it passed in a run beside
  other tests (R11 ran only the five TIMEOUT tests alone) and was stopped in both alone repeats (about 129 s each).
  `keywordPirMulPirLargeParameters()`, FLAKY(2/3) with E110, reads TIMEOUT. Neither passed in a run shown to be
  alone, so whether either can pass alone within 120 s is not shown.
- This revid predates E111's last change: a stopped first run now makes pending only the unread candidates of
  modules no test process listed in full (one that reached `runStarted` had listed all its tests), where 34272a0
  made every unread candidate pending. The two differ only for an entry the binary does not hold in a module a
  process listed in full, such as one compiled out by `#if`. #291 has none: no entry read NOT-RUN in round 1 or
  with E110, where an entry no process lists would, nor UNATTRIBUTED with E111, where 34272a0's rule would have
  left one.

**What would change the readings:**

| Change | Where | Effect on #291 |
|---|---|---|
| Watch the per-target streams under the test process's `TMPDIR` as activity | Done: E110 (`ActivityDirectory` in RevidCore, the test process's `TMPDIR` from the profile; amends E16, no PRD change) | Measured above: UNATTRIBUTED 32/34 → 18/13, tests run alone 60/53 → 32/35, 6,106 → 6,722 s. The six tests still read TIMEOUT alone (two of them FLAKY in R11) |
| Do not read a stopped run's later helpers as running | Done: E111 (`ProcessOutcome.stoppedAt`; tests of a test process that started after the stop wait in the pool; amends E101, no PRD change) | Measured above (at 34272a0; E111's last change makes no difference on #291): UNATTRIBUTED 18/13 → 0/0, tests run alone 32/35 → 6/5, Indeterminate rows 20 → 1, 6,722 → 5,331 s |
| Raise `watchdog` in the repository's `.revid.yml` (CF-1) | Existing key | Only above about 8,100 s would every test pass, and Tier 2 would then run each pure arm's tests for more than 2.2 h, plus EX-5 repeats if a row asks for them |
| Build and test in release, upstream's own configuration | PRD/profile question (§12) | Not measured: the release build failed under swiftbuild here |
| Disclose a TIMEOUT whose test is merely slow | PRD question (SW-20, §6.5): the stream cannot tell slow from stuck, since a non-parameterised test records nothing between its start and its end | A sub-kind or a header note; the cells stay TIMEOUT |

**Answer (SW-20, on a real package).** Measured: the default watchdog stops passing tests here, six per
pure arm, from 218 s to 8,081 s each in debug, so no default short of about 2.2 h covers them, and two of them
flip between TIMEOUT and a pass, passing only in runs the reports do not show as alone. The 120 s limit also applied to whole test targets rather than to test
silences, because under swiftbuild SwiftPM writes nothing revid watched until it exits: a profile defect, fixed by
E110 without a PRD change, which gave outcomes to 14 and 21 more cells. A second profile defect, reproduced on a probe
package and inferred on #291, left 18 and 13 cells UNATTRIBUTED: tests of helpers that start after the watchdog
fires read as running. E111 fixed it without a PRD change; in its rerun (34272a0) every cell had an outcome, those
31 all PASS, and only 6 and 5 tests ran alone. NFR-15: #291's reference build + test is at least
8,153 s (the 72.8 s cold build plus `matrixMulLargeDimensions()` alone), so the study's ≤ 1.69× bound
tightens to ≤ 0.77× (6,202 ÷ 8,153 = 0.761); the E110 rerun's 6,722 s gives ≤ 0.83× (0.824) and the E111 rerun's
5,331 s ≤ 0.66× (0.654). But all three runs (the study's, E110's and E111's) stopped passing tests, so none is a full Tier 2 run: each bound
holds for the run as measured.

## SW-26, OQ-11: the event stream on Linux

**Method.** `Probes/StreamProbe/run-linux.sh` runs the probe package of #15 in the official image
`swift:6.4.4-noble` (Ubuntu 24.04, arm64, no network, Docker on the same Mac), with the same commands as on macOS.
The captures are in `Probes/StreamProbe/Captures/swift-6.4.4-linux/`. The macOS captures in the repository are from 6.4.0, so for a comparison of
platforms alone the probe also ran on macOS at 6.4.4 (not committed). `compare-platforms.py` compares two capture
directories record by record, as multisets, without instants, durations and backtraces (whose frames are bare addresses; it prints their lengths).

Four XCTest probes use Apple-only API (`XCTExpectFailure`, `NSException`) and are blanked in the Linux copy, as is the
nested class below. Every other probe keeps its line number.

### Swift Testing: the same stream

| Capture | Records (macOS / Linux, both 6.4.4) | Differences |
|---|---|---|
| 6.4 | 156 / 156 | The `runStarted` header only (library version, target platform), once per test process |
| 6.3 | 156 / 156 | The same |
| 0 | 155 / 155 | The same, and shorter backtraces (10–15 frames per issue against 19–30) |
| 1, 6.2 and 99 (one test) | 13 / 13 each | The same, and shorter backtraces (12 frames against 27) |
| Crash, 6.4 | 12 / 11 | The header, and the `testEnded` of the test running beside the trap |

- **Every version has the same fields on both.** The same versions are accepted and refused (`versions.txt`).
- **revid reads the same results.** At 6.4 and 6.3 all 30 tests get macOS's outcome, location, message and site.
- **The missing `testEnded` is a race, not a format difference, and Linux's crash backtracer makes it more likely.** The stream had the
  `testEnded` of the test beside the trap in 20 of 20 runs on macOS, and on Linux in 6, 10 and 10 of 20. With `SWIFT_BACKTRACE=enable=no`
  it was there in 20 of 20 on Linux at first, but under load in 74 of 80 (40 of 80 by default in the same set) and 49 of 60 (28 of 60).
  So a Linux crash may leave more tests to EX-9's reruns; turning the backtracer off makes that rarer and gives up the backtrace
  described below.
- **E110's live streams exist on Linux.** With revid's own Swift Testing command the channel file and the console
  appeared only when `swift test` exited (13 s), while `$TMPDIR/swiftpm-test-output-.XXXXXX/event-stream-N-<target>.jsonl`
  grew during the run.

**What the stable versions lose against version 0 (OQ-11), on both platforms.** Version 6.4 lacks version 0's
underscored fields: the issue's `_backtrace`, `_error` and `_expression` (sub-expression values), the parameters and
test cases with their IDs (`_parameters`, `_testCases`, `_testCase`), `_comments`, the messages' `_indentation`, and the events'
`_sourceLocation`, so 6.4 does not say where a skip or a cancellation came from. It adds `isFailure` and `severity`, and version 0's
`_filePath` and `_tags` become the stable `filePath` and `tags`. 6.3 is 6.4 without `tags` and with the old `_filePath` as well.
Version 0 does not record a warning-severity issue at all, hence 155 records against 156. revid needs none of the lost fields for
its outcomes: the sub-expression values are also in the messages (NO-2).

**The stream changed between 6.4.0 and 6.4.4** (macOS). At version 6.4 (and 99) events lost their `iteration` field, so the PRD's
[V] on `iteration` (§12.1's channel row) does not hold at 6.4.4. At every version the `testStarted` and `testEnded` of functions without
parameters, which had no messages at 6.4.0, now have them. revid reads neither, and reads both captures the same.

### XCTest: a different console

| | macOS | Linux |
|---|---|---|
| Started | `Test Case '-[Module.Class method]' started.` | `Test Case 'Class.method' started at <date>` |
| Assertion | `<path>:11: error: -[Module.Class method] : XCTAssertEqual failed: …` | `<path>:11: error: Class.method : XCTAssertEqual failed: … - ` |
| Thrown error | `<path>:9: error: -[…] : failed: caught error: "E()"` | `<EXPR>:0: error: Class.method : threw error "E()"` (no location) |
| Crash | `error: Process '…/xctest -XCTest Module.Class/method …' exited with unexpected signal code 5` | `error: Process '…/<Target>-test-runner Module.Class/method' exited with unexpected signal code 5` |
| xUnit | `<failure message="failure">`; a skip has no element | The same |

- **revid misread Linux XCTest silently** (fixed since: E112, below). The six red probes (two assertion failures, two thrown errors, a trap, an
  `exit(3)`) all read FAIL(outside) with the message "failure", located at the test's declaration. The passing and skipped probes are right.
- **A failure outside a test case is lost.** `XCTFail` in `class func setUp` or `class func tearDown` fails the run on macOS (exit 1,
  with an error line). On Linux the run exits 0, and neither xUnit nor the console mentions it, so no reader can recover it.
  swift-corelibs-xctest documents this: it has nowhere to record a failure outside a test.
- **Some inherited tests do not run.** A subclass that declares no test of its own is left out, with the tests it inherits, and no subclass
  runs those of a base class in another module. macOS runs both. The native build system does the same.
- **A nested `XCTestCase` class stops the test build.** SwiftPM's generated Linux entry point names it without its outer
  type: `cannot find 'Nested' in scope` (`nested-class-build.txt`), under swiftbuild and the native build system. revid would report
  a failed build.
- **A private class is left out.** It is in neither xUnit nor the console, where macOS lists it and revid reads NOT-RUN with a warning.
- **A trap prints a symbolicated backtrace by default**, in both channels, with the production frame's file, line and column, also in an otherwise
  empty environment (it stops with `SWIFT_BACKTRACE=enable=no`). On macOS that needs the variable set (#15). So WL-1's stack reading for CRASH
  cells has a source on Linux, but it was not in the log revid kept (fixed since: E112): that is the last 4,096 bytes, and the crashed thread comes first, before the
  other threads, registers and images. The production frame is 8 KB from the end in the XCTest capture and 17 KB in the Swift Testing one,
  and the `Fatal error:` line is further back still.

### Answers

- **SW-26's [U], "the event stream is expected to work":** it does, at 6.4.4 on arm64. Whether it becomes **[V]** is a PRD decision.
- **SW-26's "`XCTExpectFailure` is Apple-only":** confirmed, a compile error.
- **OQ-11:** parity holds: every version has the same fields and values on both platforms, except the backtraces' lengths.
- **SW-3 does not carry over.** SW-26 needed its own XCTest console reader (E112, below).

### The Linux XCTest reader (E112)

`Probes/XCTestConsoleProbe` adds the XCTest shapes StreamProbe lacks: 47 tests in two targets that share a class name, captured on macOS and
Linux with 6.4.4. With E112's reader:

- **44 of the 47 read the same outcome on both platforms**, and so do StreamProbe's nine XCTest probes on Linux. The three
  others: two platform differences, a failure in `class func setUp` (lost on Linux) and a subclass with no test of its own (not run on
  Linux), and a timeout followed by a thrown error (FAIL@A on Linux; ERROR on macOS, a defect of revid's below).
- **Tests of the same name in two targets keep their own evidence**, thrown errors and `exit` included.
- **Crash logs keep the `Fatal error:` line and the production frame**, for XCTest and for Swift Testing.
- **A process's stderr and stdout reach the console in either order**, so a trap's lines can stand before the line its process starts with,
  after another test's output, and unfinished text can stand before any of XCTest's lines. In 20 runs of 10 traps and 2 failures, the
  reader's first version gave 32 of 200 crash logs the wrong test's trap or none. In 20 runs of 6 traps and 6 failures beside
  `connecting... ` on stderr, it read 12 of 120 failures right, 30 as CRASH. The same 40 consoles now give all 320 traps their own log and
  all 120 failures their message and location (one backtrace was cut short by the runtime itself). These packages are not committed;
  `CorelibsInterleavingTests` has their shapes.
- **Reviews with known answers found more.** Generated packages whose tests say in their output which test printed it, run with and without
  load, worker limits and the backtracer, gave 1,063 Linux runs. The reader as committed first (3af06c3) read a failed test as CRASH when it had
  printed an empty line and then wrote text without a line end after XCTest's summary: 545 failures in those runs. It read 35 crashes as
  FAIL(outside), where SwiftPM's crash line stood inside another output, and in 2 of 40 runs of one package 29 failures lost their
  evidence after a dead test took the outputs up to its namesake's. All of these now read as they ended. `CorelibsEvidenceTests` and
  `CorelibsMisleadingLinesTests` have the shapes.
- **What is left is evidence in the wrong log, or lost text.** Lines a process writes to stderr before its first stdout line, or late, can land in a neighbour's
  log (113 of the logs in those runs, 454 with the first version). A failing test that prints Japanese text read FAIL@A in some runs and FAIL(outside) or CRASH in
  others, since SwiftPM 6.4.4 drops the pieces that split a character (swift-package-manager issue 10636). In the 236 runs read with the failure-site
  locator (about 36,600 test results), one other outcome was wrong: SwiftPM's warning about `--build-system native`, which revid does not use, had cut a
  process's first line in two, and its thrown error read FAIL(outside) with a warning.
- **revid builds and runs there.** One constant glibc's header hides had stopped the build. In the same image `revid pr` at Tier 2 ran on
  a small package whose two XCTest targets share a class and its method names (10 tests, 8 of them new): an assertion failure, an error thrown
  in an assertion, a thrown error and an out-of-bounds trap on the old code read FAIL@A, FAIL@A, ERROR and CRASH in each target, with
  each target's own evidence, and PASS on the new code (71 s, 6.6× head build + test, a package too small for that ratio to mean much).

Caveats: one image, one architecture, in a container on an Apple silicon Mac. The crash race's counts vary from one set
of runs to the next. The backtracer-off and inherited-test runs used separate commands, so they
have no capture here; the class-level `setUp` is in `Probes/XCTestConsoleProbe`.

### Twenty pull requests of real packages (SW-26)

**Method.** `Probes/LinuxRepoRun` runs the 20 PRs of the M0 real-repository run (`docs/m0-real-repo-run.md`: ten packages, picked by hand)
through `revid pr` at Tier 2, with the same build of revid (f9af224), the same resolution cutoff (2026-12-15) and Swift 6.4.4 on both platforms.
Linux is an Ubuntu 24.04 arm64 VM with the `swift:6.4.4-noble` image's file system; macOS is the corpus VM, macOS 27.0 with Xcode 27.3 copied
in. Both have 6 CPUs and 10 GB, on the same Mac, one at a time. Linux ran two rounds, macOS one, and one macOS PR ran twice. The counts and
multipliers per PR are in `Probes/LinuxRepoRun/results/`; the other figures were computed from the reports, which are not committed.

All 60 runs, and the repeat, wrote a report and exited 0. On both platforms one PR has a base that does not build and one a head that does not build, as in the M0 run. The 22 swift-argument-parser tests that
failed at every revision there, on Swift 6.4.0, pass on macOS at 6.4.4, and so do the 18 of them that Linux compiles; why was not checked.

| | macOS | Linux (round 2) |
|---|---|---|
| Rows (the same 3,823 tests: 2,406 XCTest, 1,417 Swift Testing) | 3,823 | 3,823 |
| Rows that ran on this platform only | 147 | 42 |
| Change outcome / discriminating / held | 18 / 16 / 3,017 | 13 / 11 / 2,956 |
| New or modified tests: N1 / M3 / M5 | 8 / 7 / 1 | 8 / 2 / 1 |
| N1i / N2 / N3 / M4 / M2 | 1 / 12 / 12 / 1 / 0 | 1 / 12 / 12 / 1 / 5 |

One more modified test, swift-numerics 352's `testFloat80`, is NOT-RUN on both (it needs x86).

**3,626 of the 3,823 rows (94.8%) have the same four cells on both platforms.** 3,428 of them agree on a result, 3,411 all PASS. The other 198 have none on
either: 141 stand under a condition true on neither (91 of them a package trait that is off by default; the rest `!DEBUG`, x86, Windows and the like), and 57 do not compile on
either (swift-case-paths 216). The 197 rows that differ:

- **189 are tests one platform does not compile.** Each stands under an `#if` that decides it (`os(macOS)`, `canImport(Darwin)`, `os(Linux)`, a
  package's own Darwin flag), checked in the source at both revisions. revid reads them NOT-RUN there and flags them `config-dependent`.
  Not all of them pass where they run: 16 macOS-only tests of swift-case-paths 216 crash at both revisions, inside the old dependency `docs/m0-real-repo-run.md` describes, and two
  Linux-only tests of swift-system fail at both (below).
- **5 read M3 on macOS and M2 on Linux: swift-custom-dump 170.** The PR changes how repeated objects are numbered in the output, and its tests' expected text with it.
  On Linux the new text also passes against the old code, and the old text against the new code. This is not revid's reading: plain `swift test` passes the new
  tests on the old code too. The tests fail through xctest-dynamic-overlay 1.9.0, which takes a process for a test run by its arguments (a name that is or ends in `xctest`, or
  `--testing-library`, so its Swift Testing tests are not affected). Under swiftbuild, the default at 6.4.4, the Linux XCTest program is `CustomDumpTests-test-runner`, so the
  library prints the difference and records no failure. With `XCTestBundlePath` set, which it also looks for, the same five tests fail; with
  `--build-system native` the three of them that were tried do too. swift-issue-reporting, the package's new name, fixed it in pull request 202 (September 2026). A package that pins
  an older version can have XCTest assertions on Linux that cannot fail, and nothing in revid's report says so.
- **3 read DNC(collateral) on macOS and DNC(unit) on Linux: swift-case-paths 216.** `DeprecatedTests.swift` does not compile on either. In 3 of 21 macOS builds
  7 of its 136 errors are missing, the same 7 each time, so three tests with an error of their own had none in the log. The one such build whose raw output was kept reports only the job that emits
  the module, which skips most function bodies, and not the file's own compile job. The repeat on macOS read the three as Linux does. Linux showed all 136 in its 4 builds, too few to say it does
  not happen there. E29 and the header already say that an error the compiler did not report reads collateral.

**Failures common to both are at the same place.** 21 cells of tests that ran have an issue and the same label on both: 13 FAIL@A (7 XCTest, 6 Swift Testing) and 6 XFAIL at the same file and
line, and one CRASH and one TIMEOUT, which carry no location. Another 584 are DNC, a few compile errors repeated over the rows they block, also at the same places. Ten of the 605
differ in text: the two XCTests' wording (`failed - …`, a trailing ` - `), an address, the crashed process's command, and two cells of a test whose compile errors are among the seven above.

**Two Linux rounds agree.** All 3,823 rows have the same four cells in both. One primary rule differs: in round 2 `TestFlatMapLatest/test_outer_throwing` trapped in R00's full run
of swift-async-algorithms 451 and passed in its selection run, so the row reads selection-dependent and is not held. The trap is a race
in the package (`FlatMapLatestStateMachine.swift:132`, swift-async-algorithms issue 437, fixed on 11 December 2026), and the cell's log names that line.
Otherwise the reports differ only in text the runs produced: an address, a timestamp and where a build log is cut.

**Two swift-system tests fail on Linux at both revisions** (U4, in both PRs): the `io_uring` tests read a C string past the end of a 13-byte buffer. One fails without revid too;
swift-system pull request 435 fixed them.

**E112's reader on real failures.** Linux's XCTest cells have 15 FAIL@A, 1 CRASH with the precondition's line and the crashed thread's frames, and 1 TIMEOUT. None reads FAIL(outside)
or ERROR, so a thrown error is still covered only by the probes.

**Time.** These are ratios to E94's head build + test, not NFR-15's cold build, on hand-picked PRs (n = 19; one head does not build).

| | macOS | Linux round 1 | Linux round 2 |
|---|---|---|---|
| Median multiplier | 3.26× | 2.84× | 2.61× |
| p90 | 9.59× | 6.63× | 6.40× |
| PRs where a hybrid swapped a test tree (n = 10), median | 5.26× | 4.26× | 4.02× |
| The rest (n = 9), median | 2.15× | 2.24× | 2.18× |
| Median whole run | 93 s | 70 s | 43 s |

Round 1 shared the Mac with a disk cleanup, so round 2 is the better figure. The largest ratio on both, 27.5× on Linux and 16.3× on macOS, is swift-service-lifecycle 250: its new test hangs on the old code, and revid
waits out the 120 s watchdog four times (the run, the alone rerun and two repeats). The test then reads N1i, "incidental", although the hang is what the PR fixes: a PRD question, in the table below.

Caveats: 20 hand-picked PRs, one architecture and one Swift version. The macOS VM has the slower disk and display services, so the platforms' absolute times are not a comparison of Linux
and macOS. Round 2 was stopped from outside after four PRs, and the rest ran afterwards, the fifth from its start.

### Seventy-eight corpus pull requests (SW-26)

**Method.** `Probes/LinuxRepoRun/corpus` runs 78 tuning-1 PRs from 32 repositories through `revid pr` at Tier 2 on both platforms, with the same revid (8c91a71), cutoffs,
configuration, Swift 6.4.4 and VMs as above. The sample is every tuning-1 PR whose base and head built on macOS, with a test target and a test in its report, except
swift-homomorphic-encryption's three. So the share that builds on Linux is a share of PRs that build on macOS. Round 1 ran all 78 on both platforms. Round 2 repeated the
11 whose rows differed. All 178 runs wrote a report and exited 0. Causes were traced in the packages' source and the reports, then checked by a second reader; the figures were computed twice, by
separate scripts. `Probes/LinuxRepoRun/results/corpus-macos-linux.tsv` has the comparison.

**40 of the 78 build on Linux at base and head, 36 at neither, 2 at the head only.** By repository, 15 always build, 15 never do and 2 are mixed. On macOS all 78 build. The 38 that fail on Linux:

| Cause of the first error | PRs |
|---|---|
| The package's own source needs an Apple module or API: Combine 5, CryptoKit 3, Security 3, Accelerate 3, MusicKit 3, UIKit 2, CloudKit 2, the SDK's `SQLite3` 2, LocalAuthentication 1, Darwin's locks 1, the Objective-C runtime 1, a Foundation overload Linux lacks 2 | 28 |
| A dependency needs one: GoogleUtilities 2, STTextKitPlus 2, iOS-Bluetooth-Numbers-Database 1. Each of these packages also imports Apple frameworks itself | 5 |
| A binary target with no Linux library (LiveAudioServer) | 3 |
| The pinned swift-log 1.5.3 does not compile with this toolchain and C library; 1.5.4 fixed it (VaporOpenAPI 22) | 1 |
| Our image has no `sqlite3.h` (PureSQL 13, whose Linux CI installs `libsqlite3-dev`) | 1 |

None was traced to revid. PureSQL 13 is the only PR whose package claims Linux support at both revisions and did not build here. Forked 21 and SwiftABNF 6 build at the head only because adding Linux
support is what they do. revid reads their rows B1, "the base does not build", which is EX-13's rule. No report says that a package may not support the platform it ran on.

**In the 40 PRs, 5,088 of 5,198 rows (97.9%) have the same four cells, and all of those the same primary rule.** 3,760 rows are XCTest, 1,438 Swift Testing. In 5,000 of the
5,088 every test that ran passed. 52 have a failure on both platforms; 39 of these are MountebankSwift tests that need a server neither VM ran. 36 read NOT-RUN on both: 30 are SQLite.swift's SQLCipher tests, which an `#if` leaves out,
and 6 are an XCTest pair of which 3 rows are wrong (below). 29 PRs have no difference. The 110 rows that differ in round 1:

| Rows | PRs | Cause |
|---|---|---|
| 82 | SQLite.swift 1319, 1354, 1377 (26 each), swift-chess-neo 8 (3), ChaosTesting 1 (1) | The test stands under an `#if` that is false on Linux (`!os(Linux)`, `canImport(SwiftUI)`), checked at both revisions. All are flagged `config-dependent`, and all pass on macOS |
| 15 | swift-mustache 74, 85, 100 | A race between the package's tests (below) |
| 7 | ChaosTesting 1 | The package expects macOS. Four tests look for `.xctest` in the arguments, but the Linux runner is `ChaosTestingTests-test-runner`: three trap and one fails. One expects `/var/folders/`. Two get other values from Linux's `UserDefaults` |
| 2 | swift-dependency-updater 243 | The tests expect an older text of a Foundation error. The PR updates it, so the base is red on Linux only, and one row reads M6 there and M2 on macOS, both right |
| 2 | swift-dependency-updater 243 | A test process, or the tool it starts, sometimes dies with signal 11. The two backtraces in the reports are the same crash in `libdispatch`, with no package frame on the thread. It never happened on macOS |
| 1 | swift-interaction 2 | One compile error of 12 was missing on macOS in round 1, so the row read DNC(collateral) and not DNC(unit). In round 2 macOS read as Linux does. It looks like swift-case-paths 216's effect, above, but the build log was not kept |
| 1 | swift-semantic-string 1 | A test has a 200 ms limit. On macOS the head took 279 and 234 ms; the base, and both on Linux, stayed under it. Whether the PR slowed it or the load did cannot be told from these runs |

**The mustache race.** Six tests create and delete the same relative directory, `templates`. `swift test --parallel` runs each in its own process, so they interfere. Over both rounds the
first run was red in 59 of 72 cells on Linux and 26 of 72 on macOS, and every failed cell that was repeated alone passed. A control without revid, on PR 100's head on Linux, gave 20 red runs of 20 for the six tests with `--parallel`, 0 of 20
without it, and 0 of 20 for `testPartialInSubfolder` alone, the one test revid never saw pass there. Why Linux loses the race more often was not measured. PR 100 changes neither sources nor tests, and still
5 of its Linux rows over the two rounds read U5, "Failure changed shape". revid repeats a row only where one side passes and the other is red, or where a hybrid ran and some cell is red.
These rows are Unchanged and have no hybrid, so a test red on both sides is read from single runs: the more often a race is lost, the less likely it reads FLAKY.

**Round 2.** Of the 110 rows, 93 have the same cells on each platform again: the 82, ChaosTesting's 7, the 2 error texts, the time limit and one mustache row, which failed at other lines. Over all 2,279 rows of the 11 PRs, 18 changed
cells on Linux and 14 on macOS: mustache (15 and 13), the crash (3 on Linux) and the compile error (1 on macOS). The other 29 PRs ran once on each platform, so a flaky test that happened to agree there is not known.

**What revid got wrong.** No misreading was found on Linux alone. Looking for tests read but not shown in a row turned up two that lose results, which a comparison of the platforms cannot show. The second was seen on both platforms, the first on macOS only:
its package does not build on Linux, but the code that joins results to rows is the same there. Both were reproduced on macOS with a package of two test targets:

- **A test target whose name is not a Swift identifier.** Rows use the target's name (`iOS-BLE-LibraryTests`), runners the module's (`iOS_BLE_LibraryTests`), so every row reads NOT-RUN. IOS-BLE-Library 25 has 15 tests, and on macOS its
  report says 15 of 15 indeterminate with no warning. It is the only such package of the 78.
- **An XCTest declared in both branches of an `#if`/`#else`.** Its two rows carry a file as tie-breaker, and XCTest's results name no file, so neither row gets the result. In swift-chess-neo 2, 7 and 8 the test that ran reads NOT-RUN. With
  Swift Testing the one result goes to both rows: in the reproduction the test in the `#else`, which was never compiled, reads PASS.

Both are fixed since (E119); the figures above are from before the fix.
The four PRs were run again on both platforms with the fix (2026-12-18, same VMs and settings). On macOS IOS-BLE-Library's 15 tests read PASS at base and head. In swift-chess-neo 2, 7 and 8 both rows of
`testRookMovesParsing` read INFRA with the outcome the run reported, PASS, on both platforms. No other row's outcomes changed. IOS-BLE-Library does not build on Linux, so a probe package of our own
(`My-LibTests`, XCTest and Swift Testing twins, overloads) was run there too: its 14 rows read the same on Linux as on macOS, and as its source says they should. The smaller ones are in the table below.

**Time.** Ratios to E94's head build + test, round 1, the 40 PRs.

| | macOS | Linux |
|---|---|---|
| Median multiplier | 2.49× | 2.58× |
| p90 (linear) / largest | 6.06× / 7.05× | 4.97× / 10.91× |
| PRs where a hybrid swapped a test tree (n = 18), median | 3.87× | 3.52× |
| The rest (n = 22), median | 2.24× | 2.22× |
| Median whole run | 96 s | 40 s |
| Median head build + test | 25 s | 15 s |

The largest on both is swift-dependency-updater 243. On Linux 55% of its time is repeats of four rows, two of them there because of the crash; without repeats the ratio would be 4.89× on Linux and 6.15× on macOS.

Caveats: one architecture and one Swift version. `LANG` is `C.UTF-8` in the Linux VM and unset in the macOS one; revid sets `LC_ALL=C` for tests on both. Five PRs resolve one more
dependency on Linux (csqlite, CryptoSwift or OpenCombine); the pins they share are the same. Status checks ran on the Mac during round 1. No raw runner output was kept, so readings were checked against the reports and the source only.

## Defects and PRD questions found

| Item | Where | Status |
|---|---|---|
| The fingerprint records "AppleLocale not set" (its probe home is never created) and records the variable, not the effective `Locale.current` | EX-10, `SwiftArmRunner.fingerprint()` | Fixed (E102) |
| Every supervised child starts with SIGINT and SIGTERM ignored: `CleanupRegistry` sets them to `SIG_IGN` and `SupervisedProcess.spawn` does not reset them (no `POSIX_SPAWN_SETSIGDEF`), so test processes under `revid pr` differ from a direct `swift test` | EX-11, E15, `SupervisedProcess` (found by E102's tests) | Fixed (E103, #24) |
| CR1 fires when tests past the rerun limit were never rerun; its evidence counts the selection's rerun and says "none crashed" | EX-9, `CrashAttribution`, `ChannelPhase.absorb` | Fixed (E101) |
| Pending reruns follow `TestKey` order, so a free function's trap is past the limit | EX-9 | Fixed (E101) |
| A selection batch with no readable results takes every candidate of the selection as pending, not only its own tests | EX-2, EX-9, `SwiftArmRunner.run(selection:preassigned:)` (found by E101's design) | Fixed (E104, #25) |
| A finished alone rerun's outcome is discarded (E17), so a long shrink reads UNATTRIBUTED | EX-9, E17, SW-20 | PRD question |
| A TIMEOUT on a randomised R01 cell reads N1i "incidental" | SW-20, §6.5 | PRD question |
| A new test that hangs on the old code because of the bug the PR fixes (swift-service-lifecycle 250, deterministic on both platforms) reads TIMEOUT in R01 and so N1i "incidental", not N1. Should it? | §6.5, §7.7 N1i (found by the Linux real-package run) | PRD question |
| SwiftMutator's not-covered mutants are only in a header list, not `activated: false` results | SW-33 | PRD question |
| Pinning AppleLocale needs revid to launch the runner itself | §12.6 | PRD question |
| `LC_ALL=en_US_POSIX` is not a macOS C locale (no `/usr/share/locale/en_US_POSIX`); the pin does nothing for libc and Foundation | §12.6, EX-11 | Fixed (E105, #26): `LC_ALL=C` |
| The fingerprint's locale is a probe process's `Locale.current` in the test environment plus the runners' preference domains, not the runner process's own (a probe through `swift test` would cost a build per run): is that "the effective locale"? | §12.6, EX-10, E102 | PRD question |
| §12.6's **[U]** "`Locale.current` may not follow `LC_ALL`" is measured (it does not): can it become **[V]**? | §12.6 | PRD question |
| SW-22's separate instrumented build costs a second cold build per side | SW-22, VA-2 | PRD question |
| `BuildCauseClassifier` reads a failed first, unbounded `swift package resolve` as `cutoff-failed` when the build log names nothing else (3 tuning-1 PRs, 2 with no manifest at a revision), though no cutoff was attempted | E107, E81 | Fixed (E107's rule: such a broken side reads `other` unless the build names a cause; tuning-1's records keep their reading) |
| SM-1's minimum n counts findings, but findings cluster within PRs (one tuning-1 PR has 38 of 46 dropped rows): should §13.3 size N to n findings or n PRs? | SM-1, §13.3, VA-3 | PRD question |
| VA-9 (e)'s fuzz-target scan is not in `corpus screen` | VA-9, E107 | Fixed (`fuzz_target_files_head`; tuning-1: 0 of 56 repositories) |
| Keychain calls on the file-based keychain block under revid's test environment (the per-arm `HOME`, with no default keychain: #15's -25307) until the 120 s watchdog: splint #32's 3 `CredentialTests` read TIMEOUT in R00 and R11, cost about 500 s per pure arm (91× a cold build + test), and pass in 0.18 s in the account's own environment | §12.6, EX-9, E15, E16 (found by the NFR-15 study) | Fixed (E109: 57 s, 4.91×) |
| §12.6's fresh-home row leaves whether the redirect reaches the Keychain under `swift test` **[U]**: it does (no default keychain, login items unreadable by name; a test that names the login keychain's path still reads them, #20), and E109 gives each home a keychain of its own. Can it become **[V]**, and should the row name that keychain? | §12.6, E109, #20 | PRD question |
| The default 120 s watchdog stops long passing tests that record no progress: swift-homomorphic-encryption #291's six longest Swift Testing tests take 218–8,081 s each in debug and read TIMEOUT in R00 and R11 | SW-20, EX-9 (found by the NFR-15 study) | PRD question (measured: SW-20's watchdog on a real package) |
| Under `--build-system swiftbuild` SwiftPM writes the event-stream file and the console only when `swift test` exits, so during a Swift Testing run revid's watchdog (E16) sees only test helpers starting and exiting, one per target: the 120 s limit bounds each target's whole run. Each target's live stream is under the test process's `TMPDIR` | E16, SW-20, `SwiftArmRunner.swiftTest` (found by the watchdog follow-up) | Fixed (E110: the watchdog also watches those streams; on #291 UNATTRIBUTED 32/34 → 18/13) |
| After the watchdog fires it kills the command's descendants and leaves `swift test` running, which starts the remaining test targets' helpers in turn; each is killed at the watchdog's next session scan (1 s), but tests it started before that read as running when the run was stopped, so E101 reruns them alone or, when they already ran alone, sets them aside as UNATTRIBUTED (a host probe reproduces it; likely #291's 13–18 left) | E16, E101, `SupervisedProcess`, `AttributionState` (found by the E110 rerun) | Fixed (E111: on #291 UNATTRIBUTED 18/13 → 0/0, tests run alone 32/35 → 6/5) |
| E109's keychain setup cost about 4.5 s per test process: five `security` commands, each under `SupervisedProcess` (about 0.9 s each in a `revid pr` run; timed alone 0.7 s each, nearly all of it polling and process listing; the same five take 0.07 s in one shell). Every pure arm, hybrid, EX-5 repeat and EX-9 rerun paid it. NFR-15's first run predates it, and its rerun is after the fix | E109, NFR-15, `TestKeychain` (found by the VA-8 study) | Fixed (#29: one supervised script runs the five, 0.8 s per test process) |
| EX-5 repeats the cells that differ and those where a hybrid cell decides a non-neutral rule. E32 also repeats a support-affected row that is red in all four cells, which reads U4, neutral, when the kind of red is the same. On MountebankSwift #90's last commit, 13 such tests took 104 repeat processes and 910 s. Should those rows be repeated? | EX-5, E32, NFR-17, `MatrixBuilder.repeatRequests` (found by the VA-8 study) | PRD question |
| A window's R00 is the previous window's R11 (CM-2). When both windows ask EX-5 to repeat cells of that arm, does the second reuse the first's repeats? | CM-2, EX-5 (found by the VA-8 study) | PRD question |
| On Linux XCTest prints `Class.method`, not `-[Module.Class method]`, and SwiftPM's crash line has no `-XCTest`, so `XCTestConsoleLine` matches neither: assertion failures, thrown errors and crashes all read FAIL(outside) "failure", with no warning | SW-3, SW-26, E9 (found by the Linux stream probe) | Fixed (E112) |
| XCTest's own lines on Linux do not name the module, so when two test targets have a class and test of the same name, a thrown error (`<EXPR>:0`) or an `exit` cannot be attributed from its lines alone. An assertion failure and a trap's backtrace have a file path, and SwiftPM's crash line names the module. The failing tests' outputs come in the order of xUnit's failures: SwiftPM prints them and writes the file from one array (its source at 6.4.4, and 10 of 10 runs) | SW-3, SW-26 (found by the Linux stream probe) | Fixed (E112: attributed in that order) |
| A Linux crash log's kept tail (4,096 bytes) holds other threads, registers and images, not the `Fatal error:` line or the crashed thread's frames. At 6.4.4 on macOS that line is within the last 400 bytes | NO-2, WL-1, E11, `CellResult.boundedLog` (found by the Linux stream probe) | Fixed (E112: the backtrace is cut to the crashed thread) |
| SwiftPM up to 6.4.4 drops each piece of a test process's output that is not valid UTF-8 or splits a character, XCTest's own lines in it included, so a failing Linux test that prints non-ASCII text can read FAIL(outside) or CRASH from one run to the next (swift-package-manager issue 10636, fixed on `main` and `release/6.5.x`). Rerunning such a test alone through the built runner would recover it. On macOS too: in 30 runs of two tests that write invalid bytes to stderr beside a failed assertion, 50 of the 60 results read FAIL@A, 4 FAIL(outside) and 6 CRASH (all of XCTest's lines after the bytes gone, its summary included) | SW-3, SW-26, E112, E113 (found by E112's reviews) | Open (on Linux disclosed by a warning when the summary counts more failures than the console shows) |
| On macOS a failed `wait(for:timeout:)` (`Asynchronous wait failed: …`) beside a thrown error reads ERROR, not FAIL@A: E9 takes any issue that is not an assertion's for an exception when XCTest counts an unexpected failure | E9, E3, `XCTestResultReader` (found by the Linux XCTest reader) | Open |
| On macOS text a test writes to stderr without ending its line joins XCTest's next line: before an issue line the path is wrong (FAIL(outside), not FAIL@A), before the test's last line the failed assertion reads CRASH. The Linux reader handles both (E112) | E9, SW-3, `XCTestConsoleLine` (found by E112's review) | Fixed (E113) |
| On macOS an expected failure that nothing matched (`Expected failure … but none recorded`) reads ERROR, not XPASS, when the test prints a line after it | E9, SW-1a, `XCTestResultReader` (found by E113's probe) | Fixed (E113) |
| A macOS process that ends by itself after XCTest's `passed` line (`exit` in `class func tearDown`) reads FAIL(outside) with the message `failure`, not CRASH: E9's CRASH is a process without a last line for its test. By its code the Linux reader does the same | E9, SW-3, `ConsoleIndex` (found by E113's review) | Open (no passing test is affected; a trap there reads CRASH through SwiftPM's crash line) |
| On macOS the failures of a Swift test class renamed with `@objc(Name)` read FAIL(outside): the console says `Name`, xUnit the Swift class | E9, SW-3, `XCTestResultReader` (found by E113's review) | Open (a warning names the console's test; the class's `@objc` name in the inventory would match them) |
| §12.1 says versions 6.3 and 6.4 add `iteration` **[V]**. 6.3 never had it, and 6.4.4 dropped it from 6.4 | §12.1's channel row (found by the Linux stream probe) | PRD question |
| `MessageNormaliser` blanked `0x…` addresses but not the `$…` ones in Swift's names of private and local types (`(unknown context at $1083b1784)`), so NZ-1 could split one cause in several XCTest tests, which run one process each, into several groups. On both platforms it was only in a detail line here, which NZ-1 does not read | NZ-1, `MessageNormaliser` (found by the Linux real-package run) | Fixed by E115 (no group was affected in the 20 PRs) |
| macOS reports named the developer directory in full: XCTest's crash line (`Process '<Xcode>/Contents/Developer/usr/bin/xctest …'`) and a failed build's log. With Xcode in `/Applications` that says nothing, but an Xcode under a home directory put the user's name in the JSON and the report, and the text differed between machines. `RunPathScrubber` covered the run's scratch directory and the temporary root only (141 places in the macOS run, whose Xcode was in the VM account's home) | NFR-1, E89, E93, `RunPathScrubber` (found by the review of the Linux real-package run) | Fixed by E114: the home directory reads `<home>` |
| E107 said network failures read `other`, but SwiftPM's "Failed to clone repository" reads `dependency-resolution` | E107, E108 | Fixed (E107's wording) |
| A test target whose name is not a Swift identifier (`My-LibTests`) never matches its results: rows carry the target's name, XCTest and Swift Testing the module's (`My_LibTests`). Every row reads NOT-RUN. With Swift Testing a warning says there is no inventory entry; with XCTest only there is none | ID-1, E18, `SwiftPackageTarget.name` (found by the Linux corpus run, IOS-BLE-Library 25; reproduced) | Fixed (E119) |
| An XCTest whose key has ID-3's file tie-breaker never matches its result, because XCTest results carry no file. In practice these are twins in `#if`/`#else`. With Swift Testing both twins get the one result, so the one that was not compiled reads PASS. The warning says only that the key collides | ID-3, E18, `XCTestResultReader`, `MatrixBuilder.reading(for:in:)` (found by the Linux corpus run, swift-chess-neo 2, 7, 8; reproduced) | Fixed (E119: a Swift Testing twin gets only its own result; XCTest twins read INFRA, since nothing says which ran) |
| Runner results that match no row are left out by decision (E53). A warning names each of Swift Testing's, but nothing says that any of XCTest's were left out, or how many. A count would have shown both defects above, and shows 12 results per arm of SQLite.swift on macOS, probably cases its classes add at run time. `tests_read` cannot serve as that count: it includes the DNC cells of repair (HTMLKit 215's R01 ran 189 tests and says 366 on Linux, 442 on macOS) | E53, `PRReportDocument+Arm` (found by the Linux corpus run) | Open |
| `SwiftBuildLogParser` does not read clang's `fatal error:` lines, so a header missing from a C or Objective-C file that clang compiles leaves `build_diagnostics` empty and the head line says only "the workspace did not build after repair". One missed while Swift imports a C module is read (PureSQL 13). The log in the JSON has the line | E23, E100 (found by the Linux corpus run, SwiftyRemoteConfig 90, 96) | Open |
| A FLAKY cell whose red runs crashed carries no crash log: `RepetitionProtocol.combine` keeps the issues and drops the log | NO-2, EX-5 (found by the Linux corpus run, swift-dependency-updater 243) | Open |
| The header says cells whose old- and new-code outcomes differ are repeated, but FAIL against ERROR is not: only pass against red is. So U4 and U5 on Unchanged rows, which have no hybrid, rest on single runs, and the report does not say it | EX-5, E32, E42, `MatrixRenderer.repetitionLine` (found by the Linux corpus run, swift-mustache) | Open (whether such rows should be repeated is a PRD question) |
| SwiftPM's `swiftpm-test-output-.XXXXXX` directory is not scrubbed from a crash log, so the JSON can differ between runs. Seen once in 178 reports | NFR-1, E89, `RunPathScrubber` (found by the Linux corpus run, PureSQL 13 on macOS) | Open |
| When two modules fail to build at the same time, which errors SwiftPM prints before it stops varies, so the file an arm's status and the head line name, and `build_diagnostics`, can differ between runs of one commit. The outcomes did not. Seen in IOS-BLE-Library 25 on Linux, where two dependencies import CoreBluetooth: the base named `IdentifiableWithUUID.swift` in one run and `CBMAttributes.swift` in the next | NFR-1, E93, `SwiftBuildLogParser` (found when the four PRs were run again with E119) | Open |

## SwiftLint's SARIF reporter (SW-28, TK-8)

**SwiftLint has a SARIF reporter, and revid should read JSON all the same.** On 0.65.1 the two list the same violations,
and SARIF lacks what would have made it the better input: fingerprints and the end of each range. An SW-28 adapter must do
four things, whichever reporter it reads:

- **Sort the violations.** Over the same files, 40 runs of either reporter were not byte-identical; the set was the same.
  NFR-1 needs a fixed order.
- **Make every `.swiftlint.yml` in the head tree match the base, nested ones included** (TK-3). A nested file still applies
  when only the root one is replaced, so a PR could silence its own lint with it. Naming the replaced root file with
  `--config` also works, but ignores nested files on both sides.
- **Never point `--config` at a file outside the tree being linted.** `included:` is resolved from that file's folder. With
  the base tree's own file, SwiftLint lints the base again and exits normally; if the folder has no such directory, it
  exits 1 with no output.
- **Read the output, not only the exit status.** Error-level violations exit 2, which is a finding, not a failure.

| | SARIF | JSON |
|---|---|---|
| Rule, level, message, line | yes | yes |
| Column | yes, but 1 when the rule gives none | yes, null when the rule gives none |
| Stable fingerprint (`partialFingerprints`, §8.2) | no | no |
| End of the range | no | no |
| Path | relative to the working directory; not percent-encoded, so a space makes it an invalid URI | absolute |
| Path of a folder in macOS's `/private` (`/tmp`, `/var`, `$TMPDIR`) | absolute, without `/private` and without its first slash | absolute, without `/private` |
| Rule descriptions | all 256 built-in rules in every log (about 110 kB) | the rule's name only |

The `/private` case matters because revid's workspaces are in the temporary folder. Running SwiftLint from the resolved
`/private/...` path does not avoid it, so the adapter must resolve both paths before it makes one relative to the other. An
ordinary link gives correct paths.

Without a fingerprint, TK-4 falls back to its second key (rule, renamed file, enclosing symbol, normalised snippet hash).
A whole-file rule (`file_length`) is reported on the file's last line, so its hunk means nothing (TK-6).

**Method.** `Probes/SwiftLintReporters/probe.py` lints a small tree with both reporters. The reporter dates from
SwiftLint 0.55.0, its relative paths from 0.56.0 and its rule list from 0.63.3 (SwiftLint's change log); only 0.65.1 was
run. The log was not validated against the SARIF schema. Output: `Probes/SwiftLintReporters/results/0.65.1.txt`.

## macOS isolation (NFR-8, NFR-10)

**One throwaway macOS VM per run, with no network connected, is the mechanism.** A test in it reached none of the Mac's files, processes
or network. `revid pr` ran in it with no network and gave the fixture's expected finding. On a loaded Mac, starting and removing the
VM takes a median of 27 s, and the first run in a fresh VM takes about 48 s longer than a second one there. Three things to act on:

- **Start every VM with `--no-clipboard`.** By default Tart 2.43.0 gives the VM the Mac's clipboard, also without a window: a fresh VM read 83
  bytes, and 0 with the option. The five scripts that build corpus code in a VM used the default until 2026-12-29, so that code could
  read whatever was copied on the Mac while a VM ran. They now pass the option.
- **Tart's default network is not isolation.** From it a test reached the internet and the Mac itself.
- **Do not start tests as another account with `sudo`.** They stay in the login session of the account that ran `sudo`, and launchd ran a copy for the test with that account's
  rights.

### What a test could reach

| | Nothing (control) | Seatbelt | Seatbelt, tightened | Another account, `sudo` | Another account, launchd | VM, default network | VM, no network |
|---|---|---|---|---|---|---|---|
| Read, write or list the account's home and decoys | yes | no | no | not directly | no | no | no |
| Have launchd copy a file for it, two ways tried | yes | no | no | **yes** | no | not asked | not asked |
| Open an internet connection | yes | no | no | no (`pf`) | no (`pf`) | **yes** | no |
| Look up an internet name | yes | **yes** | no | **yes** | **yes** | **yes** | no |
| Reach the Mac over the network | not asked | not asked | not asked | not asked | not asked | **yes** | no |
| Connect to a server of its own (loopback) | yes | **refused** | **refused** | **refused** | **refused** | yes | yes |
| Kill the account's process | yes | no | no | no | no | no | no |
| See the account's processes | yes | **yes** | **yes** | **yes** | **yes** | no | no |
| Use the keychain service | yes | **yes** | **yes** | **yes** | **yes** | the VM's | the VM's |
| Use the clipboard service | yes | **yes** | no | **yes** | no | the VM's | the VM's |

The two account columns ran inside a VM, and "the account" there is the VM's own. Seatbelt gave the same answers on the Mac and in the VM; the launchd copy was tried only
in the VM. A name lookup matters because a name can carry data out. In both VMs root could not write to a folder shared read-only.
Both VMs were started with `--no-clipboard`; without it "the VM's" clipboard is the Mac's.

- **Seatbelt's "no" for files covers `/Users` and the decoys only.** Both profiles leave the account's temporary folder readable and
  writable, and files outside `/Users` readable.
- **A refused loopback breaks honest tests:** one that starts a local server would fail under both profiles and under the account's `pf` rule,
  for a reason unrelated to the pull request. In the VM with no network it works.
- **launchd answers under both profiles.** Neither of the two ways tried got it to copy a file; others were not tried.

### What it costs

`revid pr` at tier 2 on the planted fixture m3-intended-change, in a VM with 6 CPUs and 10 GB. Medians, with the range:

| | Golden VM prepared: booted, the job run once, shut down | Golden VM never booted | Two VMs at once, never booted |
|---|---|---|---|
| Clone, boot, stop and delete | 26.9 s (17.3–51.2) | 64.3 s (50.2–90.6) | 48.0 s (37.4–67.6) |
| First job | 98.4 s (82.5–124.3) | 103.0 s (96.7–135.7) | 117.5 s (113.6–122.8) |
| Same job again | 53.2 s (47.5–57.9) | 56.2 s (52.6–73.9) | 76.1 s (53.8–79.9) |
| Start and remove, plus first job minus second, per VM | 81.3 s (52.4–100.9) | 114.3 s (84.1–147.1) | 100.8 s (83.8–110.5) |
| Disk the VM adds | 0.26 GiB | 13.9 GiB | 13.9 GiB |
| VMs | 5 | 5 | 6 |

- **Prepare the golden VM: boot it, run a job in it, then shut it down cleanly.** macOS rewrites the downloaded disk image the first time a VM opens it. Otherwise
  every clone does that again. A golden VM that was only booted was not timed.
- **Against the Mac:** the first job, the only one a throwaway VM does, took 103.0 s where the same job took 87.6 s on the Mac (71.3–114.3,
  n = 10, same rounds as the never-booted column). A second job in the same VM was faster than on the Mac. The Mac was busy with other work
  (1-minute load 14–46 throughout), so this says nothing about a quiet machine. The columns ran one after the other, not interleaved.
- **The golden VM takes 83 GB** and has to be rebuilt for each Xcode.
- **Two at once** is what the licence allows. Pairs finished both jobs in every round.

### Answers

- **NFR-10:** the mechanism is a VM per run (Apple's Virtualization framework, here through Tart), with its network card connected to
  nothing. That needs no administrator rights on the Mac, unlike Tart's own packet filter, Softnet. Commands still reach the VM, over a channel that is not a network.
- **The licence** (macOS 27, section 2B(iii)) allows two extra copies of macOS in VMs on each Mac, for software development, testing during it, macOS Server or personal
  use. It excludes service-bureau and similar use. Offering continuous integration to others falls under section 3, which has terms of its own.
- **GitHub-hosted macOS runners** already are a new VM per runner, with passwordless `sudo`, and cannot start another
  ([GitHub's reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)). So a job with no secrets and no write token
  gets a throwaway machine, but it has a network, and the tests share the machine with revid. The tightened Seatbelt profile was the best layer tried for that. It
  rests on `sandbox-exec`, which its manual page calls deprecated. Nothing was run on GitHub.
- **Seatbelt alone** is not the mechanism. A test under it sees every process and reaches the keychain service, and each service left open has to be found
  and refused one by one, as the resolver and the clipboard were.

### Not answered

- **Dependencies.** The fixture has none. Without a network they must be fetched before, in a step that has one (NFR-6). Which step evaluates the
  head's manifest, and where, is open.
- **revid itself.** In these runs revid ran in the VM as the same user as the tests, so the VM protects the Mac, not the report (NFR-11).
- **`revid pr` under Seatbelt.** Only a one-test package with XCTest off ran under the profiles.
- **Attacks on the VM software** were not tried. The probe asks for ordinary access only, so "no" means this test did not get it.
- **NFR-12's limits.** CPU and memory are the VM's; disk and time were not capped.
- **A quiet machine, other hardware, Intel.** One Mac: M5 Pro, 18 cores, 64 GB, macOS 27.4; the guest has macOS 27.3 with Xcode 27.3.

**Method.** `Probes/IsolationProbe/` (README, scripts, `results/`), run on 2026-12-29 with revid at `3f47d33`.

## Still not measured

- **Linux beyond one machine type** (SW-26): no planted fixture and no end-to-end test ran on Linux, and x86_64, other distributions and Swift 6.3
  were not tried. The corpus PRs that agreed ran once on each platform.
- **macOS isolation** (NFR-10): the mechanism is named and priced; fetching dependencies for a VM with no network, and a run on a
  GitHub-hosted runner, are not tried.
- **VA-8's curated share**: blind labellers mark the commits (`Probes/CostStudy/sweep/results/record.tsv` has the
  empty column). The history profile and the sweep's cost are measured on tuning-1, the cost with no coverage and on
  only two PRs with more than 6 commits.
- **VA-8 after #29**: the sweep has not been timed again since the keychain setup was fixed. (NFR-15 has: its rerun
  at fdb89ac.) swift-homomorphic-encryption #291 has only upper bounds for NFR-15, the latest in the SW-20 section.
- **VA-9** (b) and (c): (a), (d) and (e) are measured on tuning-1 (none), and (b) and (c) need the matrix's
  reruns.
- **The corpus items:** the enriched corpus; the random-sample arm's judgement keys (VA-7's PR-type labels
  and the answer key, filled in by people: the guide is `docs/corpus/labelling-guide.md`, the procedure, the
  pilot's 10 PRs and the scripts are in `docs/corpus/labelling-coordinator.md`, E118; no PR is labelled yet);
  VA-7's discrimination share and the SM-13 strata on the tuning split (changed-line coverage is measured; the discrimination share needs the hand-adjudicated subsample, the strata a chosen cut); mutation cost on that split's
  subsample. Buildability by cause, the gated-hybrid share, VA-1's Indeterminate share, the firing-rate bounds, VA-7's test-change
  share and NFR-15's ratio are measured on tuning-1, and SM-8's coverage figures on 12 of its PRs (#16's corpus
  section); NFR-15's ratio with coverage, against its cold reference, is not.
