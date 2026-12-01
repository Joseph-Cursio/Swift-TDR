# Execution: implementation decisions

Scope: the first execution increment, reading one `swift test` run into normalised
per-test outcomes (PRD §6.5, §7.5 NO-1–NO-5, §11.1 `run`, §11.2, §12.1 SW-1–SW-3,
§12.5 SW-19), plus the M0 probe package that verifies the channel formats (§16 M0).
Where the PRD is silent or leaves a **[U]**, this file records the choice made and why.
Classification decisions are in `classification-decisions.md` (D1–D24); these are E-numbered.

## What this increment builds

| Area | Built | Deferred |
|---|---|---|
| M0 probe | `Probes/StreamProbe`: one probe per outcome shape, `run.sh`, captures for Swift 6.4 | Linux stream, locale and home probes, coverage cost (§16 M0) |
| Swift Testing | Event stream reader at versions 6.3 / 6.4 (SW-1, SW-1a, SW-1b, SW-2, SW-19) | `_expression` values (SW-4, M3); per-case identity (SW-6, P2) |
| XCTest | `--parallel` xUnit plus console (SW-3) | `xcodebuild` / `xcresulttool` (P1) |
| Evidence | Location, headline, detail lines, site, provenance, bounded crash log (NO-2, NO-3, NO-5) | Stack frames (E4); DNC diagnostics (SW-11) |
| Processes | Per-process segments; tests a dead process left without an outcome are marked for rerun (SW-19) | The isolated reruns themselves (EX-9), watchdog (SW-20), repetitions (SW-21) |

Nothing here runs `swift test`: running arms, overlays and reruns come next. The readers take
the files a run produced and the arm's inventory.

## M0 findings (Swift 6.4, macOS 27.3; `Probes/StreamProbe/Captures/swift-6.4`)

- **Stream versions.** `--event-stream-version` accepts `0`, `1`, `6.3` and `6.4`; `6.5` needs
  `--experimental-event-stream-version`. Records carry `"version": "6.4.0"`. 6.3 and 6.4 both
  have `issue.isFailure`, `issue.severity` and the `testCancelled` event; 6.4 adds `iteration`
  and `tags` and drops 6.3's unstable `sourceLocation._filePath`. (PRD §12.1's channel row says
  6.3 adds `iteration` too; the 6.3 capture has none.)
- **One process per test target.** SwiftPM runs each test bundle in its own process and appends
  the processes' streams to the one file, each as test records, `runStarted`, events and
  `runEnded`. Bundles with no matching tests still write an empty run.
- **SW-19 confirmed.** A `fatalError` killed its bundle's process (signal 5); its stream stopped
  without `testEnded` for the trapping test or `runEnded`, while a test that had already ended
  kept its `testEnded`.
- **SW-1a shape.** A non-intermittent `withKnownIssue` whose issue does not happen records an
  issue with `isFailure: true`, `isKnown: false` and the headline `Known issue was not
  recorded`, located at the `withKnownIssue` call. An intermittent one records nothing. A known
  issue that happens has `isFailure: false`, `isKnown: true`.
- **Thrown errors.** An error thrown out of a test, or out of its suite's `init`, is an issue
  located at the test's own declaration (the same file, line and column as the test record's
  `sourceLocation`). `Issue.record(error)` has the same headline (`Caught error: …`) but is
  located at its call.
- **Skips.** `.disabled` and `.enabled(if: false)` give `testSkipped` with no `testStarted`. A
  disabled suite gives `testSkipped` for the suite and for each of its tests.
- **Cancellation.** `Test.cancel()` gives `testCancelled` then `testEnded`. In a parameterised
  test it cancels the case only: `testCaseCancelled`, never `testCancelled`. A suite trait whose
  scope cancels gives one `testCancelled` for the suite and nothing for its tests.
- **Suite scopes and conditions.** An issue a suite trait's scope records is recorded against
  the suite's ID, and its tests then run normally. An `.enabled(if:)` condition that throws
  records one unlocated `Caught error: …` issue for the test, which never starts.
- **Time limits.** A `.timeLimit` overrun (review capture, not in the probe: it needs a minute)
  is an issue headed `Time limit was exceeded: …` located at the test's declaration, like a
  thrown error.
- **Raw identifiers.** `` `Parser.Tests` `` and `` `reads v1.2`() `` keep their backticks, dots
  and slashes in runner IDs, as in the inventory.
- **Parameterised tests.** Issues carry the function's ID; one function-level `testEnded`
  follows the cases. No case identity at 6.3 / 6.4 (SW-6).
- **Free functions.** A free `@Test` function's ID joins module and name with a dot:
  `Module.name()/File.swift:l:c` (fixed in `RunnerTestID`; it previously expected a `/`).
  Nested suites are `Module.Outer/Inner/name()/…`.
- **Stack frames.** Stable versions carry none. Version 0 has `issue._backtrace`, raw addresses
  without symbols, and `_expression` / `_error` (unstable, SW-2).
- **XCTest under `--parallel`.** Each XCTest test runs in its own `xctest` process. xUnit reports
  `XCTSkip` and a matched `XCTExpectFailure` as passes, and every failure message is
  `failure` (the PRD's **[V]** holds). The console prints the output of failing tests only:
  `path:line: error: -[Module.Class method] : message`. A thrown error reads
  `failed: caught error: "…"`, located at the throw (in production code, or in `setUp`). An
  unmatched strict `XCTExpectFailure` reads `Expected failure '…' but none recorded`. A trap
  reads `error: Process '… -XCTest Module.Class/method …' exited with unexpected signal code 5`;
  an `exit(3)` prints no such line, only the test's `started` line without a `passed` / `failed`
  line. A strict expectation without a reason reads `Expected failure but none recorded`. An
  uncaught Objective-C exception reads `<reason> (<ExceptionName>)`, and XCTest's per-test
  summary counts it, like a thrown error, as `(1 unexpected)`; assertion failures count
  `(0 unexpected)`. Messages keep their line breaks. A private class's xUnit `classname` holds
  `(unknown context at $…)`, an address that changes every run; `xctest -XCTest` selects neither
  a private nor a nested class, so under `--parallel` their tests run nothing and xUnit records
  a pass.

## Decisions

**E1. Outcome mapping (SW-1, SW-1a, SW-1b).** Each issue of a test is read as one of: a
failure (`isFailure`), a thrown error (E2), an unrecorded known issue (`isFailure`, not
`isKnown`, headline `Known issue was not recorded`), a known issue (`isKnown`, not
`isFailure`), or a warning (neither; it never changes the outcome). `testCancelled` is
CANCELLED, and so is `testCaseCancelled` (a cancelled case of a parameterised test). `testSkipped`
without `testStarted` is SKIPPED, with the runner's skip message as evidence (NO-2). `testEnded`
with nothing else is PASS. The headline check for SW-1a is text, because the stable stream has no field for it;
it is safe because the version is pinned (SW-2) and a user's `Issue.record("Known issue was
not recorded")` has the headline `Issue recorded`.

**E2. A thrown error is located at the test's declaration.** Swift Testing reports an
uncaught error at the test's own source location, which no expectation can share, so an
issue whose file, line and column equal the test record's is ERROR. The one other issue
reported there is a `.timeLimit` overrun, told apart by its pinned headline `Time limit was
exceeded` and read FAIL(outside): red, not thrown, not at an assertion. The `Caught error:`
headline is not used: `Issue.record(error)` shares it, and is a recorded failure (FAIL). An
error thrown by a suite's `init` reads the same way, so it is ERROR too, which is red but not
`@A`: N1i, not N1. So is the unlocated issue of a test that never started (a trait's condition
that threw).

**E3. Precedence within one test, highest first:** a failure at an assertion (FAIL@A); a
thrown error (ERROR); any other failure (FAIL at `setup` if one is there, else `outside`);
cancellation; an unrecorded known issue (XPASS); a known issue (XFAIL); a skip; PASS. Red
first, because a failure that happened is evidence whatever else did; FAIL@A first among
reds, because N1 rests on it and a parameterised test can fail at an assertion in one case
and throw in another. The order is fixed so that the parallel order in which issues were
recorded never matters (NFR-1); evidence issues are sorted by location, then message.

**E4. Pinned versions, no unstable fields (SW-2).** The reader reads 6.3 and 6.4 only, and
refuses a record of any other version. A toolchain is asked for its own version, and a later
toolchain for 6.4 (`SwiftTestingStreamVersion.pinned(forToolchain:)`). No underscored field is
decoded: `_backtrace` is unsymbolicated, `_expression` is SW-4 (M3). So `stack_frames` is false
for Swift Testing at 6.4, and WL-1 links `[static]` only (§11.2's **[U]**, now measured).

**E5. One segment per process (SW-19).** The file is split at each test record or
`runStarted` that follows a started run. A segment with `runEnded` finished: a test in it with
no `testEnded` or `testSkipped` is INFRA (`testStarted without testEnded`, or `listed but never
run`), unless it never started and has issues, a suite skip or a suite cancellation of its own
to read (E2, E7). A segment without `runEnded` died: its tests that ended keep their outcomes, and the rest
are left unresolved (`started-when-process-died` / `not-started-when-process-died`) for EX-9's
isolated reruns, which turn them into CRASH, a behavioural outcome or UNATTRIBUTED. A partial
last line (a process killed mid-write) is ignored; a malformed line anywhere else fails the
read, and the caller reports the run as INFRA.

**E6. Unknown means INFRA (NO-1).** An event kind outside the 6.4 set recorded against a test,
or an issue without `isFailure` / `isKnown`, makes that test INFRA with the raw value. Event
kinds that carry nothing the outcome needs (`testCaseStarted`, `testCaseEnded`,
`valueAttached`) are known and ignored. Evidence messages are the runner's text verbatim: they are evidence, not outcomes.

**E7. Suite events reach the suite's tests.** A suite's `testSkipped` or `testCancelled` skips
or cancels its tests that never started. An issue recorded against a suite (a suite trait's
scope, say) becomes an issue of every test under it, at `setup` (or ERROR when it sits at the
suite's declaration), whether or not they then ran: the runner counts it as a failure, and
dropping it would leave those rows green. Each test's own issues still decide by E3.

**E8. Failure sites come from the arm's own inventory (NO-3).** A failure inside the test's
declared span is `assertion`; inside setup code is `setup`; anywhere else is `outside`. Setup
code is every initializer in the test files (suite `init`s and fixture types alike) and every
XCTest `setUp` / `setUpWithError` override (`SetupSpanFinder`). Errors have no site. Without an
inventory the reader cannot tell, so every failure reads `outside` and `assertion_site` is
false (NO-4): N1 then falls back to N1i rather than guessing.

**E9. XCTest from `--parallel` xUnit and the console (SW-3).** xUnit gives the tests and pass /
fail; the console gives each failure's location, message and continuation lines (kept as
details). A test whose process trapped, or ended without a `passed` / `failed` line (an
`exit(n)`, a SIGKILL), is CRASH, attributed by construction because `--parallel` gives it a
process of its own, with the lines it printed as a bounded log. Among console issues,
`failed: caught error:` is a thrown error, and so is any issue that is not an assertion's
(`XCT…`, `failed - …`) when XCTest's summary counts an unexpected failure for the test (an
uncaught Objective-C exception); `Expected failure '…' but none recorded`, or `Expected failure
but none recorded`, is an unrecorded known issue (XPASS, SW-1a). The E3 precedence applies. A
private or nested class's test that reads PASS is NOT-RUN with a warning, since `--parallel`
cannot select it; its key drops the private class's `(unknown context at $…)` component. A failure the console does not explain reads FAIL(outside) with
xUnit's message and no location. Skips and matched expected failures read PASS, so
`reports_skipped` and `reports_expected_failure` are false, and so is `reports_xpass`: a
non-strict `XCTExpectFailure` that matched nothing passes silently.

**E10. Paths are package-relative.** Locations and test files under the package root are
written relative to it, accepting both `/tmp` and `/private/tmp` spellings, so readings of one
tree in two worktrees agree (NFR-1). A path outside the package keeps the runner's
`Module/File.swift` file ID. A crash line and log have the package root removed.

**E11. Crash logs are bounded (NO-2).** A cell keeps at most 4 KiB of log, the tail, marked
`[log truncated]` when cut.

**E12. The probe captures are committed evidence.** `Probes/StreamProbe/run.sh` copies the
package to `/private/tmp/revid-stream-probe` before running it, so the captures name no
developer's home and the tests can read them with a fixed package root; it replaces SwiftPM's
per-user temp directory in console captures with `$TMPDIR`. Reruns differ in timestamps,
durations and the order of parallel events, not in outcomes. The probe package is
not part of the root package; the tests read its sources (for the inventory and setup spans)
and its captures.

## Tier 0: running R00 and R11 (`revid pr`)

The second increment runs the pure arms and joins them with the classification (EX-1 at
`--tier 0`, EX-5, EX-9, EX-10, EX-11, EX-12, EX-13, NFR-4, NFR-5, NFR-7, SW-20, SW-21).

| Area | Built | Deferred |
|---|---|---|
| Arms | R00 and R11, each in a workspace written from its commit | R01 / R10 overlays (SW-8, SW-9), Tier 1 / 2 |
| Build | `swift build --build-tests`; a failure makes every cell of the arm DNC(target) | Compile repair (EX-4, SW-11) |
| Runs | Swift Testing and XCTest as separate invocations, the watchdog, EX-9 reruns | EX-7 confirmation (P1), the coverage arm |
| Matrix | Cells per class (§6.6), FI-10's count for Tier 0, held, B1, EX-5 repetition | The §7.7 rules, levels and where-to-look |
| Report | Headline, matrix, evidence, provenance (RP-1–RP-3 subset), JSON | Hunk view (WL-4), test-quality block (TQ-1) |

**E13. Workspaces are written, not checked out (NFR-4).** Each arm's workspace is the commit's
whole tree written by `git read-tree` into a private index file beside the workspace (never
inside it, so a committed file of any name is written as is) and `git checkout-index --force
--prefix` (`GitRepository.export`): the checkout, its index and its worktree list are never
touched. `git archive` is not used because it drops `export-ignore` paths a build may need.
Paths that differ only in case are all written, the last winning on a case-insensitive file
system, and the header names them. A submodule is written from its own repository in the
checkout when that repository has the recorded commit; otherwise it is left empty, the header
says so, and a failed build of that arm reads INFRA, not build-failed, since the failure says
nothing of the revision. Workspaces live under `$TMPDIR/revid-arms/<run>/<arm>/`; the run
directory holds an `owner.pid`. They are removed after the run and on SIGINT / SIGTERM
(`CleanupRegistry`), together with the lock files SwiftPM writes for them in the system
temporary directory; `revid clean` removes what a killed run left and skips runs whose owner is
a running revid (NFR-7). `--keep-workspaces` keeps them for inspection.

**E14. Two invocations per arm (EX-12).** Swift Testing runs with `--disable-xctest` and the
event stream; XCTest runs with `--parallel --disable-swift-testing` and xUnit, in every arm, so
XCTest cells always come from one process per test. Each runs only when the arm's inventory has
tests of that framework.

**E15. Every test process gets the pinned controls and nothing else (EX-11, NFR-5).** The
environment is `PATH`, `DEVELOPER_DIR`, `TOOLCHAINS`, `SDKROOT`, `USER` and `LOGNAME` from
revid's own, `SWIFT_DETERMINISTIC_HASHING=1`, `TZ=UTC`, `LC_ALL=en_US_POSIX`, and a new `HOME`,
`CFFIXED_USER_HOME` and `TMPDIR` for every process, reruns included. Nothing else is passed, so
no credential reaches a test. The build runs with revid's environment: it needs the developer's
package caches and credentials, and it is not a test run. **Not isolated on macOS:**
Foundation's temporary directory comes from `confstr(_CS_DARWIN_USER_TEMP_DIR)`, not `TMPDIR`,
and `UserDefaults` suites go through `cfprefsd` to the developer's own `~/Library/Preferences`
whatever `CFFIXED_USER_HOME` says. State a test writes there carries over between arms and runs
and stays on the machine; the header's control line says so. Isolating them needs a sandbox
profile or another user, which is not built. `AppleLocale` is not pinned (its mechanism is a
§12.6 **[U]**); the fingerprint records it as a test process reads it (`defaults read -g`), or
that it is not set, beside `LC_ALL`, since `Locale.current` follows it, not `LC_ALL`.

**E16. Supervision: a session per command, and an activity watchdog (SW-20, EX-9, NFR-7).**
Every command revid runs is spawned as the leader of a new session (`POSIX_SPAWN_SETSID`).
SwiftPM gives each test process a process group of its own, and a test's background child is
reparented to launchd when its parent exits, but both stay in the session, so the session is
what revid kills (`ProcessSession`, found with `ps` and `getsid`). The watchdog fires after
`--watchdog` seconds (default 120) with no activity. `swift test` buffers its console when it
writes to a file, so the console alone is not activity. Activity is any of: the log grows, the
event-stream file grows (SwiftPM writes it as tests end), or the session's set of processes
changes (each `--parallel` XCTest test is a process, and a build starts compiler jobs). On
timeout the watchdog kills the command's descendants, not the command, so SwiftPM survives to
write the results of what ran. Descendants that start after that are killed as they appear, and
the whole session is killed after a 30 s grace period. Members whose parent left the session (a
test's `sleep &`) are killed as they are found, since they hold SwiftPM's output pipe open. When
the command exits, whatever is left in its session is killed. On SIGINT / SIGTERM nothing new is
spawned, every registered session is killed, the directories and lock files are removed, and
revid exits 128 + the signal. The main thread is parked from then on, so it cannot read a
refused spawn as a result and finish first.

**E17. EX-9 reruns.** Swift Testing tests a dead or stopped process left unresolved are rerun one
per process, selected by their whole runner ID (`^Module.Suite/name()/File.swift:l:c$`), so a
same-named test in another file (ID-3) or an overload in the same file is not run with it. The
process dies → CRASH; the watchdog stops it → TIMEOUT. The others are then run together once
more in one process, the arm's own process model, and get that run's outcome; what is still
unresolved is UNATTRIBUTED. So a trapping test is CRASH and its neighbours get real outcomes
(EX-9's acceptance). A process that crashed while no test crashed alone is CR1, disclosed in the
header. An XCTest test the watchdog stopped (it reads "ended without a test result"), or every
XCTest test when the run produced no xUnit file, is rerun alone the same way; a process that
fails before reporting the test (a constructor that aborts, say) is CRASH for both frameworks.
At most 100 tests are rerun alone; the rest are UNATTRIBUTED with a warning.

**E18. Cells per class (§6.6).** At Tier 0 a row has an R00 cell when its class is not New and
an R11 cell when it is neither Dropped nor Silenced; a missing test reads `—` (ABSENT), a cell
the class does not use and R01 / R10 read `·`. A test the inventory has and the run does not
report reads NOT-RUN. A run result is joined to its row by module, suite path and name, and by
file when the key carries ID-3's tie-breaker. When several results still match (overloads in
one file share a key) and their outcomes differ, the cell is INFRA naming the collision rather
than one of them picked.

**E19. Tier 0's change outcomes (FI-10).** Only Unchanged rows compare R00 with R11: every other
class's pair of cells includes R01 or R10, so at Tier 0 it never counts. A row counts when both
cells are determinate (P or R) and differ; n counts every row; held counts Unchanged and
Support-affected rows that passed on both sides, and those read from XCTest, whose channel
cannot tell a pass from a skip, are counted as "passed-or-skipped" in the held line. With no
rules built, k is not broken down by level, and the header says R01 and R10 did not run.

**E20. EX-5 at Tier 0.** Rows that change outcome are rerun in both arms `--repeat − 1` more
times (default 3 runs). Each repeat runs one test alone in a fresh process, selected as in E17,
so one row's crash cannot take another row's repeat with it, and a crash or timeout counts as a
red run. A cell whose repeats read a different rule symbol (P vs R) becomes FLAKY(red/runs),
which never counts (§6.7); repeats without a behavioural outcome are left out. The header states
the protocol as run and the detection power, or that nothing was rerun with `--repeat 1`.

**E21. Broken base and comparability.** B1 (EX-13): the base does not build, or more than 20% of
its R00 cells that ran are red; the headline says so first, no row changes outcome (each is
Indeterminate(base broken): `changesOutcome` is false in the JSON), and nothing is repeated.
EX-10: arms whose fingerprints (OS, architecture, toolchain, locale, time zone, pinned variables)
differ are not compared: the later arm's cells read INFRA and revid exits 3 (RP-8's partial).
The channels are recorded per arm and may differ (an arm without XCTest tests runs one channel).
A revision without a committed `Package.resolved` resolves to the newest allowed versions, and
the header says EX-10's date cutoff is not built.

**E22. `--tier` defaults to 0 for now.** EX-1's default is Tier 2, but its arms are not built;
`--tier 1` and `--tier 2` exit 2 naming them. The default moves to 2 when they land.

**E23. Report layout and stable bytes (RP-1–RP-3, NO-2, NFR-1).** The terminal prints the
headline first; the versions, commits and package open the provenance block at the end (RP-2).
The table's columns are test, class, R00, R01, R10, R11 (RP-3). The fingerprint is printed once
when the arms agree, else per arm, and the channels per arm. A failed build's evidence is its
diagnostics, read from the whole log (the 4 KiB tail is mostly a frontend command line), with
ANSI colours and terminal links removed; they are the DNC cells' issues and the first five are
shown under the arm's status. Every path under the run's scratch directory reads `<run>/…` in
details, logs and evidence, so two runs of the same commits print the same JSON. A line
SwiftPM or a test writes with a timestamp still differs between runs, as E11's logs do.
