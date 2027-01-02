# Execution: implementation decisions

Scope: the first execution increment, reading one `swift test` run into normalised
per-test outcomes (PRD §6.5, §7.5 NO-1–NO-5, §11.1 `run`, §11.2, §12.1 SW-1–SW-3,
§12.5 SW-19), plus the M0 probe package that verifies the channel formats (§16 M0).
Where the PRD is silent or leaves a **[U]**, this file records the choice made and why.
Classification decisions are in `classification-decisions.md` (D1–D26); these are E-numbered.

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
  6.3 adds `iteration` too; the 6.3 capture has none, and Swift 6.4.4 dropped it from 6.4.)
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

**E3. Precedence within one test, highest first (amended by E43: FAIL(setup) now comes first):** a failure at an assertion (FAIL@A); a
thrown error (ERROR); any other failure (FAIL at `setup` if one is there, else `outside`);
cancellation; an unrecorded known issue (XPASS); a known issue (XFAIL); a skip; PASS. Red
first, because a failure that happened is evidence whatever else did; FAIL@A first among
reds, because N1 rests on it and a parameterised test can fail at an assertion in one case
and throw in another. The order is fixed so that the parallel order in which issues were
recorded never matters (NFR-1); evidence issues are sorted by location, then message.

**E4. Pinned versions, no unstable fields (SW-2) (amended by E124).** The reader reads 6.3 and 6.4 only, and
reads no outcome from a record of any other version. A toolchain is asked for its own version, and a later
toolchain for 6.4 (`SwiftTestingStreamVersion.pinned(forToolchain:)`). No underscored field is
decoded: `_backtrace` is unsymbolicated, `_expression` is SW-4 (M3). So `stack_frames` is false
for Swift Testing at 6.4, and WL-1 links `[static]` only (§11.2's **[U]**, now measured).

**E5. One segment per process (SW-19) (amended by E124).** The file is split at each test record or
`runStarted` that follows a started run. A segment with `runEnded` finished: a test in it with
no `testEnded` or `testSkipped` is INFRA (`testStarted without testEnded`, or `listed but never
run`), unless it never started and has issues, a suite skip or a suite cancellation of its own
to read (E2, E7). A segment without `runEnded` died: its tests that ended keep their outcomes, and the rest
are left unresolved (`started-when-process-died` / `not-started-when-process-died`) for EX-9's
isolated reruns, which turn them into CRASH, a behavioural outcome or UNATTRIBUTED. A partial
last line (a process killed mid-write) is ignored; a malformed line anywhere else fails the
read, and the run's tests are rerun (E101), since a killed process can leave such a line too.

**E6. Unknown means INFRA (NO-1).** An event kind outside the 6.4 set recorded against a test,
or an issue without `isFailure` / `isKnown`, makes that test INFRA with the raw value. Event
kinds that carry nothing the outcome needs (`testCaseStarted`, `testCaseEnded`,
`valueAttached`) are known and ignored. Evidence messages are the runner's text verbatim: they are evidence, not outcomes.

**E7. Suite events reach the suite's tests.** A suite's `testSkipped` or `testCancelled` skips
or cancels its tests that never started. An issue recorded against a suite (a suite trait's
scope, say) becomes an issue of every test under it, at `setup` (or ERROR when it sits at the
suite's declaration), whether or not they then ran: the runner counts it as a failure, and
dropping it would leave those rows green. Each test's own issues still decide by E3.

**E8. Failure sites come from the arm's own inventory (NO-3) (amended by E106: a failure inside an assertion helper the test folds is `assertion`).** A failure inside the test's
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
xUnit's message, located at the test's declaration from the arm's inventory with the detail line
`location: the test's declaration; the console gave none (E9)` (NO-2, amended by E77). Skips and matched expected failures read PASS, so
`reports_skipped` and `reports_expected_failure` are false, and so is `reports_xpass`: a
non-strict `XCTExpectFailure` that matched nothing passes silently. Linux's console is read in its own
dialect (E112). On both platforms XCTest's lines count after text a test left unfinished (E113).

**E10. Paths are package-relative.** Locations and test files under the package root are
written relative to it, accepting both `/tmp` and `/private/tmp` spellings, so readings of one
tree in two worktrees agree (NFR-1). A path outside the package keeps the runner's
`Module/File.swift` file ID. A crash line and log have the package root removed.

**E11. Crash logs are bounded (NO-2).** A cell keeps at most 4 KiB of log, the tail, marked
`[log truncated]` when cut. A Swift backtrace in it is first cut to the crashed thread (E112).

**E12. The probe captures are committed evidence.** `Probes/StreamProbe/run.sh` copies the
package to `/private/tmp/revid-stream-probe` before running it, so the captures name no
developer's home and the tests can read them with a fixed package root; it replaces SwiftPM's
per-user temp directory in console captures with `$TMPDIR`. Reruns differ in timestamps,
durations and the order of parallel events, not in outcomes. The probe package is
not part of the root package; the tests read its sources (for the inventory and setup spans)
and its captures.

## Tier 0: running R00 and R11 (`td-review pr`)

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
nothing of the revision. Workspaces live under `$TMPDIR/td-review-arms/<run>/<arm>/`; the run
directory holds an `owner.pid`. They are removed after the run and on SIGINT, SIGTERM and SIGHUP (E132)
(`CleanupRegistry`), together with the lock files SwiftPM writes for them in the system
temporary directory or in `TMPDIR` (E157); `td-review clean` stops and removes what a killed run left and skips runs whose owner is
a running TD-Review (NFR-7). `--keep-workspaces` keeps them for inspection, until `td-review clean --kept` (E135).

**E14. Two invocations per arm (EX-12).** Swift Testing runs with `--disable-xctest` and the
event stream; XCTest runs with `--parallel --disable-swift-testing` and xUnit, in every arm, so
XCTest cells always come from one process per test. Each runs only when the arm's inventory has
tests of that framework.

**E15. Every test process gets the pinned controls and nothing else (EX-11, NFR-5) (amended by
E102: the fingerprint reads the effective Locale.current; by E105: `LC_ALL=C`; by E116: a build gets a list too).** The environment is `PATH`, `DEVELOPER_DIR`, `TOOLCHAINS`, `SDKROOT`, `USER` and `LOGNAME` from
TD-Review's own, `SWIFT_DETERMINISTIC_HASHING=1`, `TZ=UTC`, `LC_ALL=C` (`en_US_POSIX` until E105), and a new `HOME`,
`CFFIXED_USER_HOME` and `TMPDIR` for every process, reruns included. Nothing else is passed, so
no credential reaches a test. The build runs with TD-Review's environment: it needs the developer's
package caches and credentials, and it is not a test run (superseded by E116: the developer's home and a list of variables). **Not isolated on macOS:**
Foundation's temporary directory comes from `confstr(_CS_DARWIN_USER_TEMP_DIR)`, not `TMPDIR`,
and `UserDefaults` suites go through `cfprefsd` to the developer's own `~/Library/Preferences`
whatever `CFFIXED_USER_HOME` says. State a test writes there carries over between arms and runs
and stays on the machine; the header's control line says so. Isolating them needs a sandbox
profile or another user, which is not built. `AppleLocale` is not pinned (its mechanism is a
§12.6 **[U]**); the fingerprint records it as a test process reads it (`defaults read -g`), or
that it is not set, beside `LC_ALL`, since `Locale.current` follows it, not `LC_ALL`
(superseded by E102).

**E16. Supervision: a session per command, and an activity watchdog (SW-20, EX-9, NFR-7) (amended by
E103: every command starts with SIGINT and SIGTERM at their defaults and no blocked signals; and by E110:
under swiftbuild the event-stream file is written only at the end, so each test target's live stream is
watched instead; and by E132: a closed terminal ends a run like Control-C).**
Every command TD-Review runs is spawned as the leader of a new session (`POSIX_SPAWN_SETSID`).
SwiftPM gives each test process a process group of its own, and a test's background child is
reparented to launchd when its parent exits, but both stay in the session, so the session is
what TD-Review kills (`ProcessSession`, found with `ps` and `getsid`). The watchdog fires after
`--watchdog` seconds (default 120) with no activity. `swift test` buffers its console when it
writes to a file, so the console alone is not activity. Activity is any of: the log grows, the
event-stream file grows (SwiftPM writes it as tests end), or the session's set of processes
changes (each `--parallel` XCTest test is a process, and a build starts compiler jobs). On
timeout the watchdog kills the command's descendants, not the command, so SwiftPM survives to
write the results of what ran. Descendants that start after that are killed as they appear, and
the whole session is killed after a 30 s grace period. Members whose parent left the session (a
test's `sleep &`) are killed as they are found, since they hold SwiftPM's output pipe open. When
the command exits, whatever is left in its session is killed. On SIGINT / SIGTERM / SIGHUP (E132) nothing new is
spawned, every registered session is killed, the directories and lock files are removed, and
TD-Review exits 128 + the signal. The main thread is parked from then on, so it cannot read a
refused spawn as a result and finish first.

**E17. EX-9 reruns (amended by E101 and E124).** Swift Testing tests a dead or stopped process left
unresolved are rerun one per process, selected by their whole runner ID (`^Module.Suite/name()/File.swift:l:c$`), so a
same-named test in another file (ID-3) or an overload in the same file is not run with it. The
process dies → CRASH; the watchdog stops it → TIMEOUT. The others are then run together once
more in one process, the arm's own process model, and get that run's outcome; what is still
unresolved is UNATTRIBUTED. So a trapping test is CRASH and its neighbours get real outcomes
(EX-9's acceptance). A process that crashed while no test crashed alone is CR1, disclosed in the
header. An XCTest test the watchdog stopped (it reads "ended without a test result"), or every
XCTest test when the run produced no xUnit file, is rerun alone the same way; a process that
fails before reporting the test (a constructor that aborts, say) is CRASH for both frameworks.
E101 replaces the order and the limit.

**E18. Cells per class (§6.6) (amended by E124).** A row has an R00 cell when its class is not New and an R11
cell when it is neither Dropped nor Silenced (R01 and R10 per §6.6, E30); a missing test reads `—` (ABSENT), a cell
the class does not use and R01 / R10 read `·`. A test the inventory has and the run does not
report reads NOT-RUN. A run result is joined to its row by module, suite path and name, and by
file when the key carries ID-3's tie-breaker. When several results still match (overloads in
one file share a key) and their outcomes differ, the cell is INFRA naming the collision rather
than one of them picked. E119 tells such declarations apart where the runner gives a line.

**E19. Change outcomes (FI-10).** At Tier 0 only Unchanged rows compare R00 with R11: every other
class's pair of cells includes R01 or R10, so at Tier 0 it never counts (Tiers 1 and 2: E30). A row counts when both
cells are determinate (P or R) and differ; n counts every row; held counts Unchanged and
Support-affected rows that passed on both sides, and those read from XCTest, whose channel
cannot tell a pass from a skip, are counted as "passed-or-skipped" in the held line. With no
rules built, k is not broken down by level, and the header says R01 and R10 did not run.

**E20. EX-5.** The cells E31 requests are rerun `--repeat − 1` more times (default 3 runs;
hybrid cells `--repeat-hybrid`). Each repeat runs one test alone in a fresh process, selected as in E17,
so one row's crash cannot take another row's repeat with it, and a crash or timeout counts as a
red run. A cell whose repeats read a different rule symbol (P vs R) becomes FLAKY(red/runs),
which never counts (§6.7); repeats without a behavioural outcome are left out. The header states
the protocol as run and the detection power, or that nothing was rerun with `--repeat 1`.

**E21. Broken base and comparability.** B1 (EX-13): the base does not build, or more than 20% of
its R00 cells that ran are red; the headline says so first, no row changes outcome (each is
Indeterminate(base broken): `changesOutcome` is false in the JSON), and nothing is repeated.
EX-10: arms whose fingerprints (OS, architecture, toolchain, locale, time zone, pinned variables)
differ are not compared: the later arm's cells read INFRA and TD-Review exits 3 (RP-8's partial).
The channels are recorded per arm and may differ (an arm without XCTest tests runs one channel).
A revision without a committed `Package.resolved` resolves under EX-10's date cutoff (amended
by E81; it first resolved to the newest allowed versions with a "not built" line).

**E22. `--tier` defaults to 2 (EX-1).** Superseded: Tier 0 was the default while the hybrid arms
were not built.

**E23. Report layout and stable bytes (RP-1–RP-3, NO-2, NFR-1).** The terminal prints the
headline first; the versions, commits and package open the provenance block at the end (RP-2).
The table's columns are test, class, R00, R01, R10, R11 (RP-3). The fingerprint is printed once
when the arms agree, else per arm, and the channels per arm. A failed build's evidence is its
diagnostics, read from the whole log (the 4 KiB tail is mostly a frontend command line), with
ANSI colours and terminal links removed; they are the DNC cells' issues and the first five are
shown under the arm's status. Every path under the run's scratch directory reads `<run>/…` in
details, logs and evidence, so two runs of the same commits print the same JSON. A line
SwiftPM or a test writes with a timestamp still differs between runs, as E11's logs do.

## Tiers 1 and 2: the hybrid arms R01 and R10

The third increment adds the hybrid arms (EX-1–EX-6, SW-8–SW-11, NO-5). The design came from
four probes on Swift 6.4 (scratch packages, recorded below) and a judged panel of three designs.

| Area | Built | Deferred |
|---|---|---|
| Workspaces | One per production revision, test trees swapped in place (SW-8) | Cached workspaces across runs |
| Manifest drift | Static per-target and package-level comparison (SW-9, D19) | `dump-package` for non-static manifests |
| Repair | File exclusion, whole build then per target, DNC(unit/collateral/target) (EX-4, SW-11) | (since E145: single tests) |
| Selection | EX-2 selection, the partner run on the same patterns (EX-6), `--hybrid-full` | EX-7 serial confirmation (P1) |
| Matrix | FI-10 pairs for every class, cell precedence, EX-5 requests per cell | The §7.7 rules and levels |

### M0 findings (Swift 6.4, macOS 27.3)

- **Swapping test trees is incremental; moving a workspace is not.** Swapping the test and
  test-support directories and rebuilding took 2.5–3.3 s whatever the production size (300 s
  clean on the large fixture); production stayed up to date. A copy of a built workspace at a
  new path rebuilt almost fully (267 s).
- **The incremental build compares modification times only.** A changed file whose time matched
  the recorded one was not recompiled and the stale test passed. `git checkout-index` writes
  fresh times; nothing restores old ones.
- **`swift test --skip-build` runs whatever bundles exist,** even after a failed build, exit 0.
- **One build does not report every failing file** under the default `swiftbuild` system (the
  PRD's SW-11 premise holds for the deprecated native system): a few files per build, varying
  between identical runs, even with `--jobs 1`. Building one target (`--target T`) isolates it.
- **Excluding by truncation** keeps an explicit `sources:` list valid; deleting warns.
- **After an exclusion, callers keep stale objects** and fail at link time unless touched.
- **A macro-expansion error** (`macro expansion #expect:2:3: error:`) is followed by
  `` `- path:l:c: note: expanded code originates here `` (28 of 28 cases).
- **A filter that matches nothing exits 0** with an empty stream; a selected test that is
  absent is therefore never inferred from the exit code.
- **One alternation `--filter '^A$|^B$'`** selects the same set as repeated `--filter`s and is
  cheaper at thousands of tests; a 1.2 MB argument list fails before `swift` runs.

### Decisions

**E24. One workspace per production revision (SW-8).** `<run>/base/workspace` hosts R00, then
R01; `<run>/head/workspace` hosts R11, then R10 (`SwiftWorkspace`). The hybrid's workspace is
the pure one with the other revision's test tree swapped in: production is never rebuilt. A
pure arm whose production does not build takes its hybrid with it (same status). Workspaces
are never cloned (a copy rebuilds fully).

**E25. The swap (EX-3, `OverlayPlan`, `HybridOverlay`).** Swapped: the roots of test and
test-support targets (SW-10) both revisions declare alike and that are not gated, plus files
under `Tests/` in no target. Each is deleted, then written from the test revision with
`git checkout-index` (fresh times; `GitRepository.export(_:to:paths:)`). Gated targets the
production manifest declares, and its test targets the test revision lacks, have the `.swift`
files they own emptied (resources stay; a file under a longer root of another target, such as a
production target nested in the root, is not theirs), so no production-revision test builds
into a hybrid. Declared roots and resource paths are created when missing. Manifests and
`Package.resolved` are never touched. Nothing is deleted or emptied through a symbolic link: a
path reached through a linked directory is replaced by the link, which is swapped as an entry. A
gitlink under a swapped path at either revision makes the hybrid HARNESS-INCOMPATIBLE before
the workspace is touched (`GitRepository.gitlinks`), so the pure arm's tree stays whole.
Returning a workspace to its own tests deletes and re-exports the swapped paths and writes the
emptied files over, from the production commit.

**E26. Every build passes `--build-system swiftbuild --no-color-diagnostics`, and bundles are
deleted first.** One flag set per workspace keeps builds incremental; colour codes are still
stripped. The `.xctest` bundles in the bin path are deleted before every build, so a bundle
present after a successful build was linked by it; tests run only after a build exits 0.

**E27. Manifest drift is read statically (SW-9, D19).** `ManifestDigest` reads each selected
manifest's syntax: the tools version (spacing and trailing `.0` ignored), the `Package(...)`
arguments other than `name`, `products`, `dependencies` and `targets`, each target call's tokens
(trivia stripped, trailing commas dropped, `Target.testTarget` read as `.testTarget`, `path:`
left to the layout's root comparison, `plugins: []` dropped) and every token outside the call.
The tools-version line is read up to any line break (CRLF manifests). A difference in the first two or the last, or a manifest that is not
static or uses the identifier `FileManager`, `ProcessInfo` or `Context` (string contents do not count;
since E91 static is the layout's reading, the environment does not count and a file read always gates),
makes both hybrid arms
HARNESS-INCOMPATIBLE (package-level). Otherwise a test or test-support target is gated when it
exists at one revision only (`target-missing`), its kind or call differs (`target-declaration`),
its root differs (`root`) or its root overlaps a production root (`overlay`); gating propagates
to the test targets depending on a gated support target over both revisions' graphs, and to a
support target all of whose test targets are gated (`support-declaration`). Package dependency requirements and production declarations do not
gate. Departure from the PRD: `dump-package` is not run, so a non-static manifest that changed gets no
hybrid cells (since E86 an unchanged one that reads no files sets no package-level reason, and its
targets are gated on the convention layout); the judged design proposed it as a fallback,
deferred.

**E28. Compile repair in every arm (EX-4, SW-11, `SwiftWorkspace.repair`) (amended by E145: a test that holds the
error is left out alone).** Round 1 is one
`swift build --build-tests`. Then each test target in the repair scope (a pure arm: every test
target; a hybrid: the swapped ones) builds alone (`--target T`) until it succeeds. A located
error in a `.swift` file under a scope root empties that file (a unit) and counts a round for
the target; an exclusion in a test-support file requeues its settled dependents. A target that
fails with no new located error (a link error, no location) or reaches `--repair-rounds` (default
5) is given up: its files are emptied and its tests read DNC(target); errors it hit in a
test-support file are still excluded, so other targets and the final build do not meet them. Before each per-target
build the remaining sources are touched (stale objects). A final whole build must succeed. A
located error outside the scope means the code does not build: a pure arm is build-failed, a
hybrid HARNESS-INCOMPATIBLE. Errors are read by `SwiftBuildLogParser`: located errors,
macro-expansion errors charged to their origin note, link errors, and unlocated errors (job and
summary lines skipped). Rounds and exclusions are reported per arm; since swiftbuild reports
failing files a few at a time and not deterministically, the header says rounds may differ
between runs (the PRD's "one build reports every failing file" is not true of swiftbuild).

**E29. DNC kinds (EX-4) (amended by E145).** A test in an emptied file is DNC(unit) when a diagnostic of any round
falls in its declaration (attributes included) or its context, else DNC(collateral)
(`DNCAssignment`). Context (`DNCContextFinder`) is the innermost enclosing type's header and
attributes, stored instance properties (not computed or static ones), initialisers and XCTest
`setUp` methods, and for a test in an extension the same of the extended type's declaration in
that file; helper methods and sibling tests are not. A file is emptied after the first build
that names its errors, so an error the compiler had not yet reported (a body error behind a
declaration error) is never seen: such a test reads DNC(collateral), and the header says so. A test in a given-up target is DNC(target). These cells are assigned
before the run and the tests are not run. Nothing is stubbed or generated (NO-5). B1 also fires
when R00 needed any repair (the base's tests do not load as written).

**E30. Cells and change outcomes at Tiers 1 and 2.** Cell precedence: not in the tier or not
meaningful (`·` / `—`); arm INFRA; arm HARNESS-INCOMPATIBLE (its reason); arm not run (`·`, the
status says why: B1 skips the hybrids); a build-failed arm's own cell, else DNC(target); the
run's cell, else NOT-RUN. FI-10 pairs (`ComparisonPairs`): Unchanged R00/R11; Support-affected,
Dropped and Silenced R00/R10; New R01/R11; Modified and expectation-rerecorded R00/R10 or
R01/R11, counted once. Expectation-rerecorded rows are meaningful in R01 (§6.4). Held stays E19.
B1 is decided once, from the pure arms' first runs, before the hybrids run; the hybrids'
selection runs and EX-5 repeats cannot change it (R00's full-run cell counts, not a selection
cell).

**E31. Selection and like with like (EX-2, EX-6) (amended by E104: each batch's candidates are its own
tests).** A hybrid runs the rows meaningful in it
(every row of its test tree with `--hybrid-full`), less the tests repair or the overlay gave a
cell. Swift Testing tests are selected by the whole runner ID the partner's full run reported
(R01 shares R11's test tree, R10 shares R00's), else by key prefix; XCTest by `Module.Class/method`.
Patterns are joined into sorted alternations of at most 256 KiB, one `--filter` each; an empty
selection runs nothing (never the whole tree). The partner then runs the same patterns in its
own state (the base workspace returns to its own tests for R00's run). For those rows the
partner's column shows the selection cell; when the full run read differently, it is kept in
the JSON (`fullRunCell`), the table shows `(full run: X)` and the row is `selectionDependent`.
Selection results are path-scrubbed like the full run's (NFR-1).

**E32. EX-5 per cell.** `MatrixBuilder.repeatRequests`: both cells of every FI-10 pair that
differs, and, where a behavioural hybrid cell sits with a behavioural red meaningful cell, the
hybrid cells and their partners. P→P is never rerun; nothing is under B1. Repeats are grouped
by workspace: the test tree on disk first, then one more swap; a re-entry applies its recorded
exclusions and must rebuild, or the arm's cells stay unrepeated with a disclosure. Each repeat
runs one test alone in a fresh process (E20), from the run its cell came from. The header's
repeated-row count is the rows actually repeated.

**E33. Report.** Each hybrid's provenance lists the roots swapped in, the emptied roots and the
gated targets with their codes; each arm its repair rounds and given-up targets; a pure arm the
selection it ran for its hybrid. The header says which selection each hybrid was compared on,
that excluded files are emptied and no test is edited, stubbed or generated, and (when rounds
went past one) that rounds may differ between runs. RP-3's collapse now needs every cell that ran
to be PASS, so a support-affected row with a DNC hybrid cell stays in the table. (Superseded by
E48 once the findings engine runs: a row collapses when its primary finding is neutral.)

## Rules and findings: the §7.7 table (`td-review pr`, `td-review rules`)

The fourth increment adds the findings engine (§7.6–§7.8, TQ-1, TQ-4, WL-1). The design came
from a judged panel of three designs and a spec-gap analysis of §7.7.

| Area | Built | Deferred |
|---|---|---|
| Rules | Every §7.7 rule as data, validated at load; gate, wildcards, primary (FI-1–FI-6) | FI-7 overrides, FI-8 suppressions (P1) |
| Exhaustiveness | FI-5 enumeration, committed Z1 set (empty), generated `docs/rules.md`, `td-review rules` | — |
| Linkage | CL-7 production hunks, WL-1 `[static]` links, X3's diagnostic hunks | `[stack]` (no stack frames, E4); WL-2 coverage |
| Report | Headline by level, level counts, TQ-1, TQ-4's not-run line, RP-3 columns, NZ-1 groups, NZ-2 cap | WL-4 hunk view, TQ-6 lead line, RP-4 Markdown, RP-5 schema |
| Run-level | C2, C3, C4 (static arm), CR1 | C1a, C1b, C5, C4's coverage arm (coverage, M3) |

### Decisions

**E34. The rule table is typed data (FI-1, FI-4, FI-6).** Every §7.7 rule is a `RuleSpec` in
one of six family enums (`UnchangedRules` … `CrossCuttingRules`): cell pattern (alternatives of
cell constraints), level and escalation, the verbatim §7.7 texts ("—" kept; the cross-cutting
rules' Condition text stands in for "Why flagged"), requirements, TQ-1 bucket and NZ-1 group
cell. One evaluator interprets them. `RuleTableValidator` checks, before any row is evaluated:
one spec per rule; non-empty texts free of FI-9's phrases; every slot resolves for every class in
scope; only U6, U9, N5, X5 name a declared outcome (§6.5) and only U8, N2, M6, M7, M8, M10, M11,
X3 name D; only H1 names HARNESS-INCOMPATIBLE/INFRA and only U7 XPASS; N1, M3, M5, M10 read no
cross-row fact; an escalation is more severe; each capability flag disables exactly §11.2's
rules; buckets follow TQ-1's lists; only M1, M2, M2s read the edit kind. A failure throws
`RuleTableError`. Levels are `VerdictLevel` cases, and `LevelSpelling.parse` rejects any other
spelling, `pending` included (FI-4). Rule-ID cases are spelled with three characters (`.u01`,
`.m2s`, `.x1r`) for SwiftLint; their raw values are §7.7's IDs.

**E35. Class-relative slots (§7.7 "Which cells each class reads").** Rules name `old`/`new`,
the four Modified slots, a concrete arm (S-rules), each new-code cell (U7) or each read cell
(H1). `ClassReads` resolves them: U-rules R00→R11 on Unchanged and R00→R10 on Support-affected;
New R01→R11; Dropped and Silenced R00→R10; Modified R00→R10 and R01→R11. S2's "R10 ≠ R11,
otherwise" is two exact patterns, R10 P · R11 R and R00 R · R10 R · R01 R · R11 P: the R10 ≠ R11
cases S1 and S3 cannot take.

**E36. The gate per cell (FI-2, FI-3, §6.5, §6.7).** A constraint on a cell matches, mismatches
(the cell is green or red and rejected) or stops (anything the predicate does not name). In one
alternative a failed fact, then a mismatch, beats a stop: a readable cell that rules a rule out
needs no determinacy elsewhere. A D, SKIPPED or XFAIL cell that a matched rule names reads as a
mismatch for every other rule. The XPASS and HI/INFRA predicates never stop. An EX-6
selection-dependent cell, an arm outside the tier, a `·` from an arm that did not run, ABSENT and
every non-behavioural or indeterminate outcome stop, each with its own text (`R01 not run (tier
0)`, `R11 FLAKY(2/3)`). Rules whose requirements the row does not meet are removed before
evaluation: they neither match nor stop.

**E37. Findings and the primary (FI-1, §6.7).** Every matched rule is recorded. Rules the gate
stopped leave one finding with the reserved ID `gate` (level indeterminate) naming its non-HI
stop cells in arm order; its table text is the reason alone, its long form `Indeterminate:
<reason>`. The primary is the highest level, then the lowest rule ID (natural order: prefix,
number, suffix; `gate` last), among findings other than B1, H1 and `gate`, unless a stopped rule
could reach a strictly more severe level: then the row is Indeterminate and the primary is the
best of B1, H1 and `gate`. With no match it is the best of those, else Z1. So a neutral match
beside a stopped rule is never held, while N4 stands beside a gated R01. This narrows FI-1's pure
level order in favour of §6.7's "any other row becomes Indeterminate(reason)".

**E38. H1 and B1 (EX-13).** H1 is recorded whenever a cell the class reads is
HARNESS-INCOMPATIBLE or INFRA. B1 is recorded on every row under EX-13, and every alternative
reading R00 or R01 is removed, so no transition is judged; N4, N5, M9 and U7, which read new-code
cells only, still evaluate.

**E39. Lower tiers (EX-1).** An arm outside the tier stops the rules that read it. N4, N5, M9
and U7 fire at every tier; Unchanged rows are judged in full at tier 0. Support-affected and
Modified rows (but M9) are Indeterminate below Tier 2; no rule falls back to another arm. The
header lists, per class, the rules the tier leaves unevaluated; X5 is not among them, since its
R00 alternative reads R00 alone.

**E40. Capabilities and the randomised flag (NO-4, §11.2, §11.4).** Capabilities are per
framework (`SwiftChannelCapabilities.byFramework`); an unknown framework is read as lossy. XCTest
rows lose U6, U7, U9, N5 and X5; with no failure site N1 is removed and N1i matches, annotated.
A randomised Support-affected row excludes S4 and carries `S4 excluded: randomised inputs, seeds
unpinned (§12.6)` when its cells read S4's pattern; U1 stands. It excludes S5 too, and S3 stands (E133). P findings on a lossy channel
carry `passed-or-skipped (xctest)`.

**E41. FI-10 after the gate.** A row counts in k when FI-10's pairs differ (`changesOutcome`),
the base is not broken and some differing pair has neither cell selection-dependent. k is broken
down by primary level. Held is the rows whose primary is U1; the level counts are test rows by
primary level (flagged levels); neutral primaries other than U1 are counted as "other neutral".
Run-level findings never count. `MatrixRow.changesOutcome` stays the pre-gate input to EX-5.

**E42. Red kind, edit kinds, CL-8 (amended by E117 and E138).** The red kind is FAIL, ERROR, CRASH or TIMEOUT; a FAIL's
site is not part of it, so FAIL@A → FAIL(setup) is U4. U5 reads single runs (EX-5 reruns P/R
differences only). M1/M2/M2s read the edit kind from class and direction: a missing or
`equivalent` direction reads `unknown`; Modified-input and Expectation-rerecorded read M2 with
the title details `(input)` and `(rerecorded)`. CL-8 runs first: a Modified-structural row whose
R00/R01 or R10/R11 pair holds two determinate, non-selection-dependent cells that read
differently becomes Modified-assertive (`unknown`) with the `classifier-contradiction` flag.

**E43. FAIL(setup) outranks FAIL@A (amends E3, NO-3).** The precedence among a test's red issues
is now FAIL(setup), FAIL@A, ERROR, FAIL(outside), in both readers. A test whose setup recorded an
issue has no trustworthy assertion result, and NO-3's acceptance ("red in setup on old code
gives N1i, not N1") then holds when an assertion also failed.

**E44. Production hunks (CL-7).** Production paths' committed blobs are diffed in process
(linear-space Myers, deletions before insertions within a run, no git configuration); changes six
or fewer lines apart join into one hunk, and lines compare by their bytes (an NFC → NFD edit is a
change). A hunk's ID is `path:start-end` of its changed lines (post-image, or pre-image for a pure
deletion, which is marked `(removed)` so it never equals a post-image span with the same
numbers). Changed symbols are the innermost named
declarations around changed lines on each side (SwiftSyntax): an init is named by its type,
accessors by their property, a line between members by the type, file scope by nothing; a line
holding only comments or whitespace by nothing, unless a comment delimiter made an unchanged line
code at one revision only (E87).

**E45. `[static]` linkage (WL-1).** A test version's referenced names come from its body, its
DNC context and the helpers it reaches by name, transitively, in its test target and SW-10
support targets, less local bindings. A test it calls counts too (E123). A version links a hunk when a name equals a changed
symbol's name on the same side, in a production module its test target reaches (no filter for a
side read by convention, disclosed). Operators and subscripts (a subscript call references
`subscript`) link only when the version also names their container. Rows union their versions'
links, stored with the row's class and its declarations' lines, so rows that share a key keep their own (D2, E119). Linking by name may
over-link; the header says so. `[stack]` is built and unit-tested but never fed (E4).

**E46. Cross-row rules.** Pass 1 evaluates every row with no replacement and no escalation. The
claimed hunks are the links of rows matching N1, M3, M5 or M10, which read no cross-row fact, so
pass 2 claims the same set. N3 is raised when it links an unclaimed hunk. X1r: a dropped or
silenced P→R row shares a hunk with another row that claims it or with a `possible-split` partner, a New row (E119); otherwise
X1, which stays most-suspicious when linkage is not built (disclosed). X2 is raised in a
test-only PR. X3 is raised when its R10 diagnostics refer to a changed base symbol and no new or
modified row links those hunks; when they refer to none it stays note. The diagnostics are the
compiler's messages repair kept for the test's body and context, read as references by E97's rules.

**E47. Run-level findings.** Test-only means every changed path is test, test-support,
resource/snapshot or provider config; manifest and unclassified paths count as possible
production changes. C3 fires on test-only. C2 fires on test-only with a row whose determinate
R00 and R11 cells differ: with no production diff every FI-10 pair runs the same code, so the
diagonal is the only movement; under B1 it is not evaluated, since R00 is not judged. C4 (static arm) fires when more than 2 rows counted in k sit in
test targets that reach no touched production module; it is disabled without module reach. CR1
is one finding per arm with an unreproduced crash; it replaces the old disclosure line. Run
findings print on a `Run:` line. CR1's evidence and members are per run (E101).

**E48. Clustering, the cap and the table (NZ-1, NZ-2, RP-3).** Each flagged row's primary gets
one key, by precedence: gate/H1/B1 reason (run counts removed); Support-affected support files;
the decisive cell's site and normalised first message; the linked hunks. Groups need two members;
their IDs are the rule and the first 8 hex digits of the key's SHA-256. The table orders by
primary level, rows counted in k first, then D24's class order and key; a group shows once
(`<ID> ×n <title> · <key>`, or `×n <reason>` for an Indeterminate group) and the Evidence block
follows the shown entries; the terminal stops at 50 entries with `… n more (--all)`; neutral
primaries without a row annotation collapse. Every row counted in k carries `unconfirmed (parallel)` until EX-7 ships;
only the JSON says so on each row (E136).

**E49. Headline and test-quality text (RP-2, TQ-1, TQ-4, TQ-5).** `k of n tests change outcome
between old and new code (…).`, then the level counts with held, then TQ-1: each new or modified
row in the bucket of its most severe matched bucketed rule (rules named in TQ-1's list order;
rows with no bucketed rule are indeterminate, named by their primary), "guarantees removed" by
the X-rule each dropped or silenced row matched, and TQ-4's not-run line. The block holds counts
and rule lists only.

**E50. Exhaustiveness and the rule document (FI-5, NZ-4).** `RuleEnumeration` evaluates every
class's read cells over ten outcomes that cover every distinction a rule can see (a test keeps
the list complete against `Outcome`), crossed with tiers 0–2, three capability profiles, B1, the
randomised flag, Modified edit kinds and the cross-row facts (about 220,000 evaluations, run in
parallel and merged in setting order). It checks the invariants on every combination; the Z1 set
is empty and committed. `docs/rules.md` is generated from it, checked byte for byte by a test
(`TD_REVIEW_WRITE_RULES_DOC=1 swift test --filter RuleDocument` rewrites it) and printed by
`td-review rules`; it publishes the D or declared cells no rule names, for PRD review. Every rule is
unmeasured until SM-1 runs (NZ-4); the header fingerprints the table (every rule's levels, texts,
facts, requirements, bucket and resolved alternatives per class).

### Departures and questions for the PRD

- E37's ceiling, the reserved `gate` ID, X3 not raised without a named hunk, C2 reading R00 ≠
  R11, E43's reorder of E3, gating EX-6 selection-dependent cells, the "other neutral" count, and
  X1r's split branch needing a shared hunk are deliberate readings (above).
- Literal readings kept until the PRD owner answers: should N4 and M9 read "R11 R or D" (a new or
  modified test that does not compile at head is Indeterminate today)? Should Unchanged XFAIL →
  XFAIL be neutral like U9 (every `withKnownIssue` test read Indeterminate on every PR)? Yes: E127.
  Should U7 fire on XPASS → XPASS? §6.6 promises Tier 1 shows whether modified tests
  discriminate, but every M-rule except M9 reads R10. An `arguments:`-only change (D8) fires M2; one that
  only adds cases no longer does (E138).
  A deleted test target's dropped tests read HARNESS-INCOMPATIBLE in R10 (SW-9), so H1, not an
  X-rule, judges them. Since E155 X6 does. `docs/rules.md` lists every such family.

### Review

Four reviewers, each checked by an agent that tried to refute what it found, confirmed 28 of 36
findings; all are fixed, each with a test. The behavioural ones: C2 fired under B1; the tier header
listed X5, which still fires on R00; X3's where-to-look claimed the diagnostics named nothing when
linkage had not run; C4's disabled reason was wrong when linkage failed; the fingerprint missed
patterns and facts; group entries lost their title, escalation and badge and Evidence ignored the
groups and the cap; a pure deletion's hunk ID could equal another hunk's; a D2 collision's rows
shared one link set; subscripts never linked; an NFC → NFD edit gave no hunk; the normaliser was
Swift-specific; the deleted-test-target line was missing; and `td-review pr` still said CL-7 and CL-8
were not built.


## Hunk view and lead order (WL-4, TQ-6)

The fifth increment adds the hunk-centric view and the evidence-driven lead order to `td-review pr`'s
terminal report. Appendix A's golden now covers A.1's M1 variant in full, down to the hunk view.
RP-4's Markdown comment and RP-5's schema are still to come; both will reuse the model below.

### Decisions

**E51. The hunk view (WL-4, RP-3).** `HunkView` builds one entry per CL-7 production hunk;
`HunkViewRenderer` prints it under `WHERE TO LOOK`.
- *Header:* the hunk's short path (RP-3's `ShortPath`) and lines, then its changed symbols'
  display names: head side, else base side, deduplicated, at most three, then `+n more`.
  `(new file)` or `(file deleted)` marks a whole-file change; a pure deletion keeps its
  `(removed)` lines. In a modified file, a head symbol with no base symbol of the same name and
  container reads `convert(_:rate:) (new function)`, after its kind (A.1's "(new function)"); a
  renamed function therefore reads as new.
- *Links:* a row links a hunk through WL-1's `[static]` or `[stack]` links (`RowVerdict.links`)
  and through the hunks X3's diagnostics name (`[diagnostic]`). Links come from the row, not the
  primary finding, so a gated row still shows under its hunks.
- *Lines:* one `behavior` line per linked row: the level word (RP-9), the rule ID, the test, the
  old code's cells → the new code's cells (R00/R01 → R10/R11, two arms a side joined by `/`, one
  side named by arm, labels as in the table), and the link methods. A gated row reads its reason
  instead of a rule and cells. Rows are in the table's order (`FindingTableRenderer.precedes`). The instrument label `behavior` is
  there for TK-7's fixed instrument order from M2.
- *Collapsing:* linked rows that collapse in the table (neutral, no annotation) are counted, not
  listed (`n rows link it (--all lists them)`). An NZ-1 group's rows under one hunk show once
  (`+n more`). More than 10 lines under one hunk are counted (`+n more linked rows (--all)`). A
  hunk no row links reads `no test row links it`. `--all` lifts all three.
- *Order and cap:* hunks go by the most severe linked primary level, neutral included, then by
  hunk ID (TK-7's order); unlinked hunks come last. NZ-2's cap of 50 applies to hunks, with
  `… n more hunks (--all)`.
- *Empty states:* `static linkage not built (<reason>)`, or `no production hunks`. Without the
  findings engine there is no section.

**E52. Lead order (TQ-6, RP-3).** `LeadOrder` is computed by the findings engine and kept in
`FindingsReport.lead`, so the JSON carries the decision.
- *Discriminating* rows are new or modified rows in TQ-1's discriminate bucket (their most severe
  matched bucketed rule is N1, M3, M5 or M10), the same population TQ-1's "1 of 4 discriminate"
  counts. `FindingsReport.discriminating` now uses this definition too. *Flipped* rows are the
  other rows counted in FI-10's k after the gate (E41).
- The table leads when either count is non-zero:
  `lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first`, with each list
  holding distinct rules in table order. Otherwise the hunk view leads:
  `lead: no discriminating or flipped tests: hunk view first`, or under B1
  `lead: base broken (B1), no change of outcome counted: hunk view first`.
- A gated row can still count in k (E41: an unnamed D cell elsewhere stops a more severe rule, and
  E37's ceiling makes the primary the gate finding). Its rule is listed as `gated`, as TQ-1 lists
  it, never by the internal `gate` ID.
- The line ends the headline block (A.1). The two sections follow in that order, then the Evidence
  block and the provenance.

### Departures and questions for the PRD

- A.1's behaviour lines are illustrative and differ from line to line ("(assertion looser)", "(3/3)",
  rows joined by ` · `). E51 uses one line per row with the level word and the cells, and leaves
  repetition counts and annotations to the table.
- The B1 lead line is not in TQ-6; it states the deciding condition the way TQ-6 asks.
- A.1's `Exchange.swift:1-30` reads `(new function)`. The golden models it as a whole new file, so
  it reads `(new file)`; a new function in an existing file reads `(new function)`.
- Should held rows that link a hunk `[static]` say more than a count? WL-3 needs held coverage
  for that, so M1 counts them.

### Review

Three reviewers (spec, correctness, tests), each checked by an agent that tried to refute what it
found, confirmed 6 of 7 findings; all are fixed. The behavioural one: the lead line printed the
internal `gate` ID for a gated row counted in k. The header gained the `(new function)` marker.
The rest were test gaps: the golden's section-order check matched the table's WHERE TO LOOK
column, and nothing pinned row order under a hunk, the head-else-base header rule, deduplication,
or the lead line's place after a `Run:` line. Two fixes were mutation-checked: putting each bug
back makes its test fail.

## The PR report document and its schema (RP-5)

The sixth increment makes `td-review pr --format json` a versioned document with a published JSON
Schema, and commits Appendix A's document as the first conformance golden (§11.4).

### Decisions

**E53. The PR report document (RP-5).** `PRReportDocument` is a wire model built from the
report; the internal types keep their own Codable forms.
- *Envelope:* `schema_version`, `header`, `headline`, `lead`, `test_quality`, `run_findings`,
  `groups`, `rows`, `hunks`, `changed_paths`. Version `1.0`: a breaking change (a field removed,
  renamed or retyped, an enum value removed) bumps the major version; an addition bumps the minor.
  The classification document stays at its own `0.1`.
- *Keys:* snake_case, from one key strategy (`DocumentEncoding`), which leaves keys that start
  with an upper-case letter alone, so cells are keyed `R00`…`R11`. Nothing else is a dictionary
  keyed by user data (module reach is a list), so no module or path name is ever rewritten.
  Keys are sorted (NFR-1).
- *Optional fields are left out when absent,* not written as `null`. The one `null` is an
  unknown trial budget inside `trial_budgets`.
- *Header (RP-1):* tool and profile versions, base and head with how each was chosen, the package
  path, the tier, each arm, the repetition protocol with RP-1's detection power and
  `fresh_process`, the pinned controls, the rule table's
  fingerprint (`measured: false` until SM-1), disabled rules, linkage state with module reach,
  and the disclosure lines, findings engine's included. Arms carry their status, channels,
  fingerprint, counts, warnings, build diagnostics, selection, repair and overlay. Raw per-test
  results and build logs stay out, since every test's cell is in its row.
- *Rows:* every row, sorted by key, with all four cells keyed by arm (outcome, its §6.5 label,
  run, provenance, issues, log, the full-run cell), row facts, and the verdict with every
  finding (FI-6: rule, level, title, why flagged, why benign, evidence, links, where to look).
  A where-to-look entry is `{kind, hunk?, link?, path?}`.
- *Hunks:* the hunk view's model, uncapped and ungrouped (E51), in its order, each with its
  spans, symbols, most severe linked level and `behavior` evidence items (row, class, rule,
  level, counts-in-k, link methods, and NO-5's `provenance`: `tool-generated` when a cell the
  primary finding rests on is). From M2, TK-7's instruments add items here.
- *Groups:* each member is `{id, class}`, since a D2 collision's Dropped and New rows share a
  key. `FindingClusterer.assign` now gives a row the group of its own key and class, so the other
  row of a collision no longer inherits it (a bug the JSON would otherwise have published).

**E54. The schema (RP-5).** `PRReportSchema` builds the JSON Schema in code, so every enum is
the Swift cases (`CaseIterable`, `Outcome.kinds`, `WhereToLook.kinds`,
`FindingClusterer.keyKinds`). `docs/schema/td-review-pr.schema.json` is that output, checked byte
for byte (`TD_REVIEW_WRITE_SCHEMA=1 swift test --filter PRReportDocument` rewrites it); `td-review
schema` prints it.
- It uses a small subset of draft 2020-12: `type`, `properties`, `required`,
  `additionalProperties: false`, `items`, `enum`, `minimum`, `$ref`, `$defs`. Every object is
  closed, so a field the encoder adds or drops fails validation until the schema says so.
- The tests carry a validator for exactly that subset (`SchemaValidator`). It errors on any
  other keyword, so it never passes a document by skipping a constraint, and it checks the schema
  itself: closed objects, required names that are properties, live references, no unused
  definitions.
- Validated: Appendix A's document, a fixture that sets every optional field, a report without
  findings, every FI-9 report variant, and the end-to-end runs' real output (tier 2 with hybrids,
  tier 0).
- Every optional property in the schema appears in at least one validated document, so the
  encoder cannot drop a rare field unnoticed; the only `null`s are unknown trial budgets.
- *Versioning:* each version's schema validates exactly that version's documents (closed objects,
  `schema_version` fixed). A consumer of 1.0 that meets 1.1 should read it ignoring unknown
  fields, not validate it against the 1.0 schema. When the generated schema differs from the
  committed file, the test's message says which part of the version to bump before
  regenerating; nothing can tell a removal from an addition for it.
- FI-6's acceptance holds: a finding without `why_flagged` or `why_benign` fails validation.
  TQ-5 and TK-10: no property names a score, grade, weight, trust level, percentage or rank.

**E55. The conformance golden (§11.4).** `docs/conformance/ledger-pr42-m1.json` is Appendix A's
document in its M1 variant, with A.1's RP-1 header (four arms that ran, the pinned controls, the
changed paths behind its hunks), checked byte for byte (`TD_REVIEW_WRITE_GOLDEN=1 swift test --filter
PRReportDocument` rewrites it). It is large (about 600 KB) because every one of its 215 rows
carries its findings' texts, as FI-6 asks.

### Departures and questions for the PRD

- A.5 is illustrative: it keys the test's suite as `suite`, runs as `"3/3"`, and cells by arm
  with only the arms that ran. The document keeps the model's names (`suite_path`), records
  repetition in the header, and writes all four cells (NOT-MEANINGFUL where an arm is outside
  the tier).
- RP-5 lists timelines; they belong to commit review (M3/M4) and are not in 1.0.

### Review

Three reviewers (spec, correctness, tests), each checked by an agent that tried to refute what it
found, confirmed 7 of 14 findings; all are fixed. Behavioural: NZ-1 groups stamped a D2
collision's other row with the group (pre-existing, now class-aware), evidence items lacked NO-5's
provenance, and the JSON header lacked RP-1's detection power. Test gaps: the golden had no arms,
controls or changed paths; optional fields only the kitchen sink reaches, and `case_key` /
`tie_breaker_file`, were never checked; one null assertion could not fail. The optional-coverage
test was mutation-checked: dropping `full_run` and `overlay` from the encoder makes it fail.
Rejected: version-bump enforcement and minor-version compatibility (documented above instead),
zero headline counts without findings and unsorted build diagnostics (unreachable or per-input),
and runner results with no row (rows come from the inventory, E53).

## The Markdown PR comment (RP-4)

The seventh increment adds `td-review pr --format markdown`, the comment a CI step would post (M5
posts it). It is built from the same entries, hunk view and provenance lines as the terminal
report, and Appendix A's comment and terminal report are committed as golden files (§11.4).

### Decisions

**E56. The PR comment (RP-4).** `MarkdownComment` renders GitHub-flavoured Markdown.
- *Order (RP-2, A.2):* `### TD-Review: <base> → <head>` (the CLI knows no PR number);
  the headline paragraph (B1, k in bold, the level counts in A.2's capitals, the test-quality
  block on one line, the run-level findings, TQ-6's `Lead:` line), joined by hard breaks; the
  findings table and the hunk view in TQ-6's order; the lower levels; the collapsed-row count;
  any warnings; then the provenance.
- *Findings table (RP-4, NZ-2):* the terminal's entries (neutral rows without an annotation
  collapse, NZ-1 groups show once, the terminal's order), suspicious or above only, at most 5,
  then `… n more suspicious-or-above (m rows)`. Columns are A.2's: Level, Test, Class, old code
  (R00 / R01 that ran), new code (R10 / R11 that ran), Finding, Where to look. The finding is
  bold, with its replacement or split partner after it; in a row counted in k the new code's
  cells are bold too. Bold is never the only signal (RP-9): the level is a word in every row.
- *Why flagged (FI-6):* each entry in the table gets a `<details>` with the primary finding's
  why flagged, its evidence cells, up to three runner messages per cell and why it might be
  benign. A rule text's backtick-quoted parts render as code.
- *Hunk view (WL-4, TQ-6):* the terminal's rendering (E51) in a fenced block, so its alignment
  and its words stay as they are. It is open under `**Where to look (n hunks)**` when it leads,
  else collapsed in `<details>` after the table, as A.2 tucks it away.
- *Lower levels (RP-4, VA-3):* one `<details>` per level below `suspicious` (verify, note,
  indeterminate, uninformative, expected, annotated neutral), each a table of that level capped
  at the terminal's 50 entries, so P3 finds any rule by ID there. Held and other collapsed rows
  are a count.
- *Provenance (RP-1):* the terminal's provenance block, findings lines included, in a collapsed
  fenced block, then A.2's one-line `<sub>` footer: commits, versions, tier, repetition, pinned
  controls, the unmeasured rule levels, NFR-11's integrity limit and where the full report is.
- *Integrity limit (RP-1, NFR-11):* every format now states it. The terminal's provenance and
  the JSON header's disclosures carry `integrity (NFR-11): the evidence holds against
  reward-hacking the suite, not against code attacking the harness; arms run unsandboxed (NFR-8,
  M5)`. NFR-11's own wording ("trustworthy") is on FI-9's deny list, so the line follows A.1's.
  It is a new disclosure string, not a new field, so the schema stays at 1.0.
- *Escaping (NFR-14):* anything a test, runner or repository supplies (test names, runner
  messages, paths, warnings, B1 and gate reasons, HARNESS-INCOMPATIBLE reasons, escalations,
  group keys) is written only as a code span whose fence outruns the backticks inside, a
  `<code>` element with entities, or a fenced block whose fence outruns any backtick run inside.
  Line breaks read as spaces and a `|` in a table cell is escaped. GitHub does not autolink
  `@mentions` or `#refs` inside code, which backslash-escaping would not prevent. TD-Review's own
  texts are backslash-escaped prose.
- *Not in M1:* RP-4's 60 KB limit and lowest-level-first truncation are M5 (P1); until then the
  caps bound the comment. `--all` changes the terminal only.

### Departures and questions for the PRD

- A.2's test names drop the module (`FormatterTests/formatsZeroAmount()`); the comment keeps the
  full key, as the terminal does, since two modules can share a suite name.
- A.2's level line reads `HELD 208 (41 execute changed lines)` in the v0.5 block; the comment
  follows the rendered copy above it (`HELD 208; whether they execute the change: unknown`).
- NZ-2 caps the comment's suspicious-or-above groups. `verify` sits below `suspicious`, so a
  verify row (M10, "the most common shape of an intended change") goes in its `<details>`. Should
  verify lead with the suspicious rows?
- A.2's summary `Where to look (5 hunks + 1 outside)` counts TK items outside the diff; those
  arrive in M2.

### Review

Three reviewers (spec, correctness, tests), each checked by an agent that tried to refute what it
found, confirmed 4 of 13 findings; all are fixed. Behavioural: no output stated NFR-11's
integrity limit, which RP-1 requires of every format (pre-existing in the terminal and JSON,
and missing from A.2's footer shape). Test gaps: the NFR-14 checker treated `<code>` elements as
opaque, so dropping the entity step from `htmlCode` passed every test; NZ-2's cap was never
tested with more than one group; the full-run cell, `Run:`, `OTHER NEUTRAL` and passed-or-skipped
branches were only checked for structure. Both escaping fixes were mutation-checked: putting the
bug back makes the hostile-input test fail. Rejected: a table-first lead whose deciding rows are
below suspicious (NZ-2 puts them in their level's section, and the lead line still says why), the
open hunk view repeating capped rows (RP-4 lists it as its own part), the comment without the
findings engine (unreachable: only a broken rule table leaves it unset, and its warning shows),
and the hunk view's `(--all)` hints (they name the terminal flag that lists the rest).

## The configuration file (CF-1, CF-2, CF-3)

The eighth increment adds `.td-review.yml` with CF-1's core keys, the known-flaky list (CF-2), the
precedence and its disclosure (CF-3), and `td-review config --explain`.

### Decisions

**E57. The file (CF-1).** `.td-review.yml` at the package root, parsed with Yams (the project's
first non-Apple dependency, chosen for full YAML) as a node tree, so every error names the line.
- *Which revision:* the base commit's committed file (NFR-4), never the head's or the checkout's.
  A PR therefore cannot loosen the evidence about itself (most plainly: list its own regressing
  test as known-flaky), as TK-3 reads providers' configs at base. A PR that changes the file gets
  a warning that the change applies once merged. `--config <file>` reads a file from disk instead
  and the header names it.
- *Keys:* `test_support`, `snapshots`, `known_flaky` (lists of strings), `tier` (0–2), `repeat`
  (EX-5's k, 1–100), `watchdog` (SW-20's timeout, positive seconds), `pinned` (variable names to
  values). The keys are named after the CLI flags they stand beside, so precedence reads plainly.
  CF-1's P1 keys are not read yet.
- *Errors (RP-8: exit 2):* an unknown key (the message lists the keys), a wrong type, a value out
  of range, a key set twice, YAML that does not parse, a file that is not UTF-8 or cannot be read.
  An empty file, one of comments only, a bare `---` or a null sets nothing; YAML aliases read as
  what they name. A duplicate key is caught by Yams, which marks its first use; TD-Review reports
  the line of the repeat, found by renaming the earlier uses in a copy of the text (`RepeatedKey`). It
  keeps the first use's line when the key is written with escapes, an anchor or a tag, or sits in a
  mapping no key takes.

**E58. Precedence and disclosure (CF-3).** Command line > `.td-review.yml` > the profile's default,
per key (`ResolvedConfig`). `--tier`, `--repeat` and `--watchdog` have no built-in default on the
command line any more, so TD-Review can tell a typed value from a default. The provenance block opens
with `config (CF-1, CF-3): .td-review.yml at base 3f1c2ab; …`, then every key, its value and its source
(`command line (--tier)`, the file, `--config`, or `profile default`). The JSON header carries the
same as `config: {file, entries: [{key, values, source}]}`; with the new rule ID below, the schema
is 1.1 (additions only). `td-review config` prints the resolved values; `--explain` prints the header's
lines. `td-review classify` reads only the two declaration keys and names them in its header.

**E59. Declarations (IN-6 "profile + CF-1", SW-10, OQ-2, CL-2).**
- *`test_support`:* each named `.target` or `.systemLibrary` is test support whatever SW-10
  infers, also when inference is off (products not static, or no product names the code under
  test). Its dependent test targets are those that reach it through dependencies (inferred support
  and the other declared targets count as links); one no test target reaches marks every test
  target. Any other name (unknown, a test target, an executable) is disclosed and ignored. Under the
  convention layout a declared name is `<source dir>/<Name>/` and marks every test target. Declared
  targets are swapped in the hybrids with the tests (SW-8), as inferred ones are.
- *`snapshots`:* globs over package-relative paths (`**` spans directories; `*` and `?` stay inside
  one). A matching path that is not a `.swift` file, and that the profile classes production or
  other, is `resource/snapshot`; it marks every test target Support-affected (cause `resource`),
  since nothing says which tests read it, and the hybrids swap it with the tests (§6.6). Paths in
  test or test-support targets keep their class; Swift sources are never snapshots. CL-4's
  Expectation-rerecorded class (P1) is not built, and its disclosure shows for declared snapshots
  too.

**E60. The known-flaky list (CF-2).** Keys as the report prints them
(`LedgerTests.ClockTests/expiresAfterTimeout()`). A row matches by its key or, when the PR renamed
or moved the test (ID-5), its base key, since the list is the base commit's. Listed tests still run.
- A listed row whose outcome changed (it counts in FI-10's k) leaves k, and its primary becomes a
  `known-flaky` note, whatever the rule was: CF-2 says listed tests' transitions are notes. The
  note is a pseudo-rule like `gate` (not in §7.7's table, its fingerprint or `docs/rules.md`),
  titled `Known flaky (CF-2): U2 Regression demoted`, with the replaced finding's evidence, links
  and where-to-look; the replaced finding stays recorded in the row's findings, so the JSON shows
  it.
- A prior never creates a verdict: a listed row that did not change outcome keeps its verdict, and
  a listed change of outcome is no evidence anywhere else either. It fires no run-level rule (C2
  leaves it out; C4 already counts only rows in k), and a demoted M3, M5, M10 or N1 does not count
  as discriminating in TQ-1, the headline or TQ-6's lead (the row is Indeterminate in TQ-1).
- Every flagged listed row is annotated `known-flaky (CF-2)`; a held listed row is untouched.
- The provenance says how many tests are listed and how many changes of outcome read as notes,
  and names listed keys no row has.

**E61. Pinned variables (EX-11, EX-10).** `pinned:` variables are set in every test process of
every arm and rerun, beside the profile's own pins; they join the fingerprint's `pinned` field, so
arms that disagree are never compared, and they are disclosed as one more control ("configured
variables (CF-1)": what they can mask is not assessed by TD-Review). They may not set what TD-Review sets
itself: its pins (`SWIFT_DETERMINISTIC_HASHING`, `TZ`, `LC_ALL`), the variables passed through to
find the toolchain, or the fresh home (`HOME`, `CFFIXED_USER_HOME`, `TMPDIR`); that is an error
with the variable's line, the first one's when the file sets several.

### Departures and questions for the PRD

- CF-1 names the keys "k" and "timeout"; the file uses `repeat` and `watchdog`, the CLI flags'
  names.
- Should `pinned` be allowed to override TD-Review's own pins (a project that tests under
  `LC_ALL=de_DE`, say)? M1 refuses, so every run of a repository pins the same way.
- CF-2 does not say whether a known-flaky flip counts in FI-10's k. E60 leaves it out, since the
  list says the flip is not evidence, and the provenance counts it.

### Review

Three reviewers (spec, correctness, tests), each checked by an agent that tried to refute what it
found, confirmed 11 of 15 findings; all are fixed. Behavioural: a listed test's flip still fired
C2 in a test-only PR; a listed test the PR renamed was never matched (the list uses base names);
a demoted M3 still counted as discriminating in TQ-1, the headline and the lead; a file holding
only `---` or a null was rejected; the provenance said rows read as notes when a kept primary did
not (the rule is now uniform: every listed change of outcome is a note); declared snapshots lacked
the CL-4 disclosure; a duplicate key's error had no line. Test gaps: nothing drove the list or the
declarations through `td-review pr`'s pipeline (now `SwiftMatrixPipeline.analysis` and
`findingsContext` are tested, and the tier-0 end-to-end run reads `known_flaky`, `tier` and
`pinned` from a committed `.td-review.yml`); a file added or deleted by the PR and an unreadable
`--config` were untested; the snapshot classification was tested with one test target only; the
convention layout's declared support was never built into `PackageTargets`. Rejected: a demoted
row's hunk claims for X1r and N3 (cross-row analysis runs on the verdicts before the list applies,
as CF-2 says listed tests still run), a declared support target production depends on (the user's
declaration, OQ-2), a YAML null under `pinned` (read as its text, consistently), and the rule ID
repeated in a known-flaky group's title.

## Use-case acceptance (UC-1 to UC-4)

The ninth increment adds M1's use-case acceptance: one small package per use case, its PR
committed into a temporary repository and taken through the real `td-review pr` binary at tier 2
(`UseCaseAcceptanceTests`, `TD_REVIEW_E2E=1`, about 3½ minutes). All four passed on the first run.

### Decisions

**E62. One fixture per use case, read from the JSON (UC-1 to UC-4, §4).** Each scenario asserts
the M1 acceptance column clause by clause, from RP-5's document (`PRDocument`) rather than the
text layout, so a change of wording does not break it; UC-2's headline clauses are text, so that
scenario reads the terminal and the comment.
- *UC-1, bug fix:* `discounted(_:percent:)` divides by 10 instead of 100; the PR fixes it and adds
  `tenPercentOff()`. The new test is N1 (`expected`; R01 `FAIL@A`, R11 `PASS`; in k), linked
  `[static]` to `Price.swift` and never `[stack]`; the two unchanged tests are U1 and held is 2.
- *UC-2, refactor:* a loop becomes `reduce`. The headline reads `0 of 3 tests change outcome
  between old and new code.` with `held: 3`, the hunk view leads, and neither the terminal nor the
  comment nor the JSON says "clean" or any other deny-listed phrase (the JSON carries strings the
  terminal never prints, such as the determinism controls' names).
- *UC-3, behaviour change:* an edited expectation that fails on the old code is M3 (`verify`;
  P→R; R→P), and an edited test that needs a new function is M10 (`verify`; R01 DNC).
- *UC-4, suspicious:* a deleted test whose old spec fails on the new code, with no test covering
  its hunk, is X1 (`most-suspicious`); an `==` loosened to `>` is M4 (`suspicious`); a test helper
  loosened so a regression passes is S3 (`most-suspicious`; R00 P, R10 R, R11 P).

*Review.* An adversarial review checked spec fidelity and test strength. It confirmed one gap: UC-2
ran the deny-list check on the terminal and the comment but not on the JSON. UC-2 now also reads
the JSON (changed 0, held 3) and runs both checks on it. Four other suggestions were rejected as
beyond the M1 clauses and already covered elsewhere:
- no links on the unchanged rows (SwiftLinkage end-to-end);
- X1 versus X1r (the Ledger end-to-end and FindingsEngine tests);
- an S3 helper in a separate support target (the overlay swaps whole test-side roots;
  HybridOverlayTests);
- FI-10's k and n in UC-4 (FI-10's own fixtures).

## M1 P0 sweep

An audit of every M1 P0 requirement against its acceptance column, each confirmed gap adversarially
verified against the code and the PRD before it was fixed. The entries below record what each fix
decided where the PRD left a choice.

### Decisions

**E63. Outcome cells say `instrumented: false` (WL-6).** M1 runs no coverage, so the separation holds
by construction; the acceptance names the field, so every `Cell` and `FullRunCell` of RP-5's document
carries `instrumented: false` (a constant, not a stored choice) and the schema allows only `false`
(`Schema.alwaysFalse`, `enum: [false]`, since the validator's subset has no `const`). A coverage run
(SW-22, M3) will feed its own fields, never a cell. Schema 1.2.

**E64. Every match shows `method`, `score` and `threshold` in the PR document (ID-6).** `MatrixRow`
carries the classifier's `TestMatch` (not `RowFacts`: no rule reads it), and the document's row writes
it as `match`, absent for New and Dropped rows; the schema's `TestMatch` requires all three keys and
lists the four methods. The classify JSON already carried it; a test now checks the keys there too.
The TQ-5/TK-10 schema test allowed no property containing "score"; it now walks property names and
allows exactly `TestMatch.score`, a single matcher's figure for one row (the PRD names it), not an
aggregate of evidence. Appendix A's fixture gives its 211 rows present on both sides a `key` match, as
the matcher would. Schema 1.2.

**E65. The static case delta reaches `td-review pr` (ID-4).** `MatrixRow.caseDelta` is copied from the
classified row; the document writes its annotation as `case_delta` (`1 case added (static)`), the
terminal and comment tables append it to the finding column (the plain table, without the findings
engine, after the class), and a row carrying it no longer collapses as neutral, since it is a row
annotation (RP-3). The annotation is TD-Review's own template with a count, so the comment writes it as
prose (NFR-14 covers supplied text). The exact acceptance string is asserted on a SwiftSyntax fixture
(`[1, 2]` → `[0, 1, 2]`: one row) in the classify text and the PR document.

**E66. RP-1's cache hits are stated as none.** No workspace or result cache exists (EX-15, the IN-2
cache, is P1), so the provenance block, the comment's details and the JSON disclosures carry
`cache hits: none (no cache is built; every arm is built and run from scratch, EX-15)` before the
integrity limit. A string, not a field, so the schema does not change for it.

**E67. Appendix A's golden prints `—` for absent cells (RP-3, E18).** `LedgerFixture` filled every
cell it did not set with NOT-MEANINGFUL, so the dropped row's R01/R11 and the new rows' R00/R10 read
`·` where A.1 and the real pipeline (`MatrixBuilder.armCell`) read `—`. The fixture now follows E18:
a cell whose arm's test side lacks the test is ABSENT. Eight cells change in the terminal and JSON
goldens; the comment's table shows only cells that ran, so it does not change. No finding changes.

**E68. Each arm carries its IN-2 key (synthetic tree hash).** `SwiftClassification.analyze` hashes
each side's package-relative `(path, blob SHA)` pairs into two partitions (`PartitionHashes`,
`path NUL sha LF` lines in byte order, SHA-256). The test partition is what a hybrid swaps in
(§6.6): test, test-support and resource/snapshot paths. Every other path (production, manifest,
provider config, unclassified) keys the production partition, so a change TD-Review cannot place still
changes a key. A submodule's gitlink adds its `(path, recorded commit SHA)` pair, placed by its path
like a file (production for vendored code): the arm's export builds the submodule at that commit
(E13), so a pointer-only change changes the key. `ArmKey` hashes the production revision's production partition, the test revision's
test partition, the EX-10 fingerprint without `channels` (what was read follows from the keyed test
tree and toolchain, as in the comparability check) and the header's version line (TD-Review and
profile). The pipeline keys every arm after comparability. The document's `Arm` requires `key`,
`production_key` and `test_key` (whole hashes). Provenance prints `trees (IN-2): production …,
tests …` under each SHA, where a head partition equal to the base's reads `(same as base)`, and a
`key (IN-2)` line per arm, where an arm sharing an earlier arm's key names it (CM-18's R01 = R00).
Text shows 12 digits. One run cannot know an earlier run's key, so "the header says so" means the
base's trees are printed beside its SHA: after a rebase onto an advanced main, the base production
hash differs between the two reports. The comparison itself is EX-15's (P1). The overlay's gating
and emptying are not keyed; they follow from the two partitions and the manifests in them. Schema 1.2.

**E69. Randomised rows disclose unpinned seeds (§12.10, §12.6, OQ-19).** When any row carries
`randomised-inputs`, `ClassificationDisclosures.seedsUnpinned` is the first property line, before
SW-15's: an outcome difference on a randomised row may come from redrawn inputs, not the code. It is
a classification disclosure, so `classify` and all three `td-review pr` formats carry it; Appendix A has
no randomised row, so no golden changes.

**E70. The dropped-throw note is disclosed from the resolved pin (SW-1, §12.10).** `PropertyBasedPin`
reads the `Package.resolved` each production revision's workspace holds after its build (the
committed file, or the one SwiftPM wrote), not the commit: that is the version the arm's tests ran
against, even when nothing is committed. A pin is matched by identity `swift-property-based` (a
registry identity ending in it, or a format-1 URL). 1.0.0 through 2.0.1 is affected, and so is a
pin with no version (a branch or bare revision: the defect is open upstream); a later version is
not. When a row is randomised, the toolchain is Swift 6.2 or later and either workspace resolved an
affected pin, `td-review pr` adds one header line after the run lines, naming each affected pin with its
revisions (base, then head). A workspace with no `Package.resolved` resolved no remote package, and
one whose export failed ran nothing, so neither adds the line. A vendored copy reached through
`.package(path:)` is not pinned and is not recognised. Not a schema change (a disclosure string).
The pin is read in `ArmContext.adoptPureWorkspace`, the call that registers the workspace, and
`PropertyBasedPipelineTests` checks it reaches `SwiftMatrixPipeline.report`'s disclosures.

**E71. TQ-5's three phrases each have a test.** `DenyListTests` checks "high-quality tests" (with
case and whitespace runs) and "trustworthy" beside "well-tested", and a TQ-5 test asserts each is
reported by its listed spelling.

**E72. IN-3's refusal is tested through the binary (D17).** `CLIExitCodeTests` runs `classify` and
`pr` with the default head on a fixture whose tracked test file is edited after the commit: exit 2,
`uncommitted changes (IN-3)` and the path on its own indented line on stderr, nothing on stdout.
`classify` with an explicit `--head HEAD` on the same dirty tree exits 0: the check is skipped.

**E73. ID-2's "no class" half goes through the inventory and the classifier.**
`IdentityStabilityTests` inserts blank lines and a comment above a test, and in a second case a new
test: the moved test keeps its `TestKey` while its span start shifts, and its row is Unchanged with
no reasons and no support causes; the inserted test is New.

**E74. EX-2's row decision is `SwiftMatrixPipeline.selectedRows` (pure).** `selection(for:)` maps
its result to runner filters; behaviour is unchanged. `HybridSelectionTests` gives 50 Unchanged
rows beside one New, Support-affected, Dropped and preassigned Modified row: R01 selects New and
Support-affected, R10 Support-affected and Dropped, `--hybrid-full` every row with a key in the arm,
never a preassigned one. The hybrid end-to-end fixture has no Unchanged row (its manifest change
makes every row Support-affected), so its `R01 ran 3` / `R10 ran 5` lines pin "meaningful less
preassigned"; the Unchanged exclusion is the unit test's.

**E75. EX-9's attribution is `CrashAttribution` (pure).** `isolate` holds the former body of
`isolateSwiftTesting` with the alone and together runs injected; matching a survivor to the together
run's results is `SwiftTestRun.match` (what `result(for:)` did). `unreproducedCrash` is CR1's test.
`CrashAttributionTests` covers CR1 (a crashed process whose tests all pass alone), CRASH alone with
real neighbour outcomes, TIMEOUT alone with its message, a survivor missing from the together run
(UNATTRIBUTED) and the rerun limit. No end-to-end case for a crash that needs two tests overlapping:
its timing would make it flaky. XCTest's path is unchanged (`--parallel` already isolates). `attribute` replaces `isolate` and
`unreproducedCrash` (E101).

**E76. SW-11's give-up decision is `SwiftWorkspace.giveUpReason` (pure).** It returns the stopped
build's reason, `link error` or `no location` when a round has nothing new to exclude, `round limit
(N)` when round N still has fresh errors, else `nil`; `repairTargets` calls it unchanged. A
parameterised test covers each reason and two continuing rounds. `roundLimit` (hybrid end to end)
reruns the shared-helper fixture with `--repair-rounds 1`: CalcTests reads `DNC(target) (round
limit (1))`, its four R01 cells are one NZ-1 group, and R01 runs only the XCTest row. No link-error
fixture end to end: whether swiftbuild reports a link failure in the per-target round or only in the
final build was not settled, and the unit test covers the mapping.

**E77. Every FAIL cell carries a location and a message (NO-2).** A red issue the runner did not
locate is placed at the test's declaration with a detail line saying so: in XCTest, a failure the
console did not explain (E9, amended) takes the inventory's span start
(`FailureSiteLocator.declaration(of:file:)`, which without a file uses the key's ID-3 tie-breaker,
else the one file declaring it, and gives none when several do); in Swift Testing, an unlocated
red issue takes the stream's test record, else the inventory. The site is read from the runner's own
location first, so a substitute never makes a failure `assertion`. An xUnit failure with an empty
`message` gets TD-Review's `xUnit reported a failure without a message, and the console gave none`.
Without an inventory (and, in Swift Testing, a test record) the location stays absent; the schema
keeps `location` optional, since a declared or ERROR cell may lack one. Appendix A's fixture gives
its three FAIL@A cells evidence: A.5's for the dropped test (`LegacyTests.swift:27`), and two of its
own in the same form, so the comment and terminal goldens gain their evidence lines. Tests assert
the invariant over the committed captures (`stream-6.4`, `crash-6.4`, `xctest-parallel`,
`xctest-crash`) and Appendix A's committed document.

**E78. The context hash and its members (SW-14, ID-1).** `InventoryEntry` carries `contextMembers`
(sorted, spelled by TDReviewCore's `ContextMember`: `decl:<Suite.Path>.<name>`, `attributes:<Suite.Path>`,
`trait:<text>`, `resource:<name.ext>`) and `contextHash`, SHA-256 over the sorted `member<TAB>text`
lines, the text being the trivia-stripped declaration (the D9 support-item text), so formatting is not
a change. `TestContextBuilder` (TDReviewSwiftProfile) builds them per test target after the declaration
walk: the suite's setUp/tearDown (sync or async, and XCTest's class-level `class func setUp()` /
`tearDown()`, which run around every test of the class and which no test names), `invokeTest`,
init/deinit and stored instance properties, in any file, plus an XCTest class's ancestors'; the attribute lists of the suite and its
enclosing suites; the test's traits; every support declaration reached by name from the test's whole
declaration (attributes and `arguments:` included) and from the members above, transitively, a type's
name reaching its init, stored properties and attributes; and the `forResource:` string literals (with
`withExtension:` / `ofType:`) of the test and anything reached; a read whose name is not a literal (a
parameter, an interpolation, `nil`, `forResourcesWithExtension:` / `forResourcesOfType:`, `resourceURL` /
`resourcePath`) is the member `resource:*` (`ContextMember.anyResource`). The call graph goes by name with no
index and does not resolve locals, so it over-reaches (a local `ledger` reaches every declaration named
`ledger`), never under-reaches what it can see. Helpers in SW-10 test-support targets are not
inventoried and so are not members; their paths stay target-wide causes (E79). `SupportItem` gains
`names`, the declared names, so the core can spell an item's members. IndexStoreDB stays P2.

**E79. `--support-scope callgraph` narrows by context members (CL-2, SW-14).** `classify` and `pr`
take `--support-scope target|callgraph` (default `target`, unchanged). Under `callgraph`,
`SupportAnalysis` keeps a D9 item cause for a row only when the row's base or head `contextMembers`
contain one of `ContextMember.members(of:)` for the changed item, and a resource cause only for rows
with a `resource:` member naming the file (file name, or stem when the literal has no extension), and
only when some test of the module names it; otherwise the resource marks the whole target, since
snapshots and computed names are never literal. A row with `resource:*` keeps every resource cause of its
module, so one literal reader cannot hide a reader that goes through a helper taking the name. Manifest causes, SW-10 test-support paths and items
that declare no name (top-level code, macro expansions) mark the whole target, so a missed helper
cannot hide S1/S3. A row that lost a cause this way is flagged `narrowed` (a new `RowFlag`, in the
schema), and the header's support-scope line reads "support scope: callgraph (narrowed, CL-2, SW-14):
…" in place of the target line. The scope is not a `.td-review.yml` key in M1 (CF-1's key list has none).

**E80. A frozen conformance inventory (ID-1).** `docs/conformance/inventory-fixture/` is a small
package (a Swift Testing suite with init, a stored property and suite traits, an XCTest case with
setUp, helpers, a resource literal, a parameterised, a silenced, a config-dependent and an
`XCTSkipIf` test), and `docs/conformance/inventory-fixture.json` is what `td-review inventory --format json`
prints for it (`InventoryRenderer.json`). `InventoryGoldenTests` compares the library's output byte for
byte and rewrites it with `TD_REVIEW_WRITE_GOLDEN=1`; `InventoryCLITests` compares the built binary's
output with the same file.

**E81. The resolution cutoff (EX-10, SW-9; amends E21).** `td-review pr --resolution-cutoff YYYY-MM-DD`
(`ResolutionCutoff`, TDReviewCore) sets the day; a value that is not a real calendar day exits 2. The
default is the run date in UTC; the corpus passes the PR's merge date, and one value applies to both
revisions. Only a production revision whose exported workspace has no `Package.resolved` is touched,
and only in that workspace: `CutoffResolution` (TDReviewSwiftProfile/Resolution) runs `swift package
resolve` (the unbounded graph, transitive packages and a mirror of each repository under
`.build/repositories`), lists each mirror's tags with `git for-each-ref` (`creatordate`: the tagger's
date for an annotated tag, the commit's for a light one), and moves every pin dated after the cutoff
to `pick`'s tag: the newest release version dated by 23:59:59 UTC on the cutoff day and not above
the unbounded pin (non-version tags and pre-releases skipped). A branch pin moves to
`git rev-list -1 --before=<cutoff>`; a bare revision stays. The rewritten file (SwiftPM's other
fields kept) is resolved again; a pin SwiftPM moves (its requirements reject the version) is
excluded and the next older tag tried, up to 3 rounds. What is still dated after the cutoff is
disclosed as "cutoff … could not be met for …" and keeps SwiftPM's version: the run still builds,
and M0 counts the case as a buildability cause. A failed `swift package resolve` is disclosed as "<rev> has no Package.resolved; cutoff <day> not
applied: …", never with the "resolved: cutoff" wording, and the build resolves on its own; the
revision's arms then carry no `resolution_cutoff` (`CutoffOutcome.appliedDay`). Every command runs under `SupervisedProcess` with the build's inactivity
timeout. The hybrid builds in the same workspace, so R01 and R10 inherit the production revision's
cutoff pins (SW-9). The header reads "<rev> resolved: cutoff <day> (no Package.resolved)", then the
pins sorted by identity; each arm whose production revision was resolved this way carries
`resolution_cutoff` in RP-5's document (schema 1.2, optional). A revision with a committed lock file
records no cutoff, so two runs on different days still print the same bytes. Recording resolved
versions per arm and the test-dependency differs line stay P1. `CutoffResolutionTests` covers the
pick, `ResolutionCutoffEndToEndTests` (TD_REVIEW_E2E) a file:// dependency tagged 1.0.0 and 1.1.0 under
different `GIT_COMMITTER_DATE`s.

## Doc-lint (M0)

The PRD's reading guide promises an M0 doc-lint that "checks that every reference resolves to the
requirement it names". `swift run doc-lint [--root <path>]` (the `DocLint` library, Foundation only,
and the `doc-lint` executable) prints `path:line: message` per violation, sorted, and exits 1, or a
one-line summary and exits 0; usage errors and a root without the PRD exit 2.
`RepositoryDocLintTests` runs it over the repository in `swift test`.

### Decisions

**E82. What defines, what refers, and where.** Definitions: a PRD table row whose first cell is the
ID alone (`| EX-8 |`, bold or not), or a bold lead followed by its priority (`- **SW-13 (P0)**`);
a bold ID without one (the revision notes' `**FI-10's headline …**`) is a mention. The families are
the reading guide's fifteen area prefixes plus G, NG, UC, VA, SM, RK and OQ (`RequirementFamilies`);
suffix letters are distinct IDs (SW-16a does not define SW-16). Sections come from numbered headings,
`## Appendix A` (§A) and its subsections (§A.1); decisions from the bold leads `**D1.` / `**E1.` of
the two decision records. Fenced code defines nothing. An ID defined twice is a violation at its
second line. References are read from the PRD, every top-level `docs/*.md` (the generated
`docs/rules.md` included), `CLAUDE.md`, `README.md`, `Package.swift`, the `.swift` files under
`Sources`, `Specs`, `Tests`, `Probes` and `docs` (the conformance fixture's sources), the probes' `.md` and
`.sh` files, and the specs' `.md` and `.feature` files; captures, goldens and JSON are generated and never read. Ranges (`EX-1–6`, `RP-1–RP-3`,
`NFR-8 to NFR-10`, `NFR-8 through NFR-10`, `EX-1 - EX-6`, `UC-5a–d`, `E63-E81`, `§7.6–§7.8`,
`§7.6-7.8`) and lists (`IN-1–3, 6`, `VA-7/8/9`, `D1, 2`, `§7.6, 7.8`, `§§1–11 and 13–17`) expand to
every ID they name, and may wrap to the next `///`, `//` or `>` line. A bare number after `,`, `and`,
`or`, a tight hyphen, `to` or `through` inherits the prefix only when it ends at punctuation (a spaced
dash and a string literal's backslash count) or a line end, so `SW-23, 2,000 tests`, `EX-5, 2–3 runs`
and `SW-20 to 120 s` name one ID; after `/` a word may follow (`the VA-7/8/9 profiles`), since counts
are never written after a slash. A spaced hyphen needs the prefix repeated. A list continues past a
parenthetical without digits (`CM-16 (coverage half and not-run line), 18–20`); one with digits
(`CF-1 (P0), 2`) ends it. A bare `§` range end shallower than its start stays under the start's
parent (`§12.8–10` is §12.8 to §12.10); `§12.8–§13` names its two ends. `Appendix A` / `Appendix A.1`
written out are §A / §A.1. An uppercase suffix (`SW-1` then `A`) is read, so the typo is reported.
`D<n>` / `E<n>` are decisions only in Swift sources, the project guides (the probes' READMEs among
them), the specs and the decision records, and after a lowercase word's hyphen (`per-E62`, not `R-E4`); in the
PRD, other prose and shell scripts they can be anything. A `§` path followed by a letter (`§4b`)
belongs to another document. Nothing inside a URL or a Markdown link target is read. Bare rule IDs
(U1, M3, X1r) and arm IDs (R00) are not read in prose, since M1 is also a milestone;
`RuleTableValidator` checks the rule table against itself. `ReferenceFormTests` and
`FalsePositiveTests` pin each form read and each one refused.

**E83. The allowlist is for the change log only.** `Allowlist.entries` names a file, an ID, the `##`
heading the reference must sit under and a reason. It holds the IDs the PRD's own change log says
were removed or split (two entries: a removed ID under v0.1 → v0.2, and the use case v0.4 split
into UC-5a–d); any other unresolved
reference is fixed where it is written. An entry that matches nothing is itself a violation, so a
fixed reference takes its entry with it; the entry's own declaration names its ID without using it.
`FR`, v0.1's prefix, is a retired family: any FR reference is unknown unless allowlisted.

**E122. Quoted acceptance strings are read by sentence (§16 M0).** The doc-lint also checks the PRD's acceptance cells
against Appendix A (`GoldenQuoteLinter`). A sentence that names `Appendix A`, `Appendix A.4` or `A.1's` binds every
double-quoted string in it to the fenced blocks of that part of the PRD; "(M1 variant)" binds it to
`docs/conformance/ledger-pr42-m1.txt`. The appendix's prose does not count: it also quotes retired and M1-only wording. A.4's
tables are not read either, so a quote from one is reported until the check learns to read them.
Whitespace is collapsed on both sides, because the goldens wrap. No other spelling binds, and a quote whose sentence
names no golden is skipped without a message, so a string meant for the golden must name it in its own sentence. Seven
strings are bound (CM-3, CM-12, CM-15, TK-7, TQ-1, TQ-3, UC-5a) and all match; CM-12's and UC-5a's cells were reworded
to name A.4.

## Real-repository run (M0)

`td-review pr` was run on 20 merged PRs of ten public SwiftPM packages (apple/swift-algorithms,
swift-argument-parser, swift-numerics, swift-system, swift-async-algorithms, swift-log,
swift-http-types, swift-server/swift-service-lifecycle, pointfreeco/swift-custom-dump and
swift-case-paths). Fourteen of the eighteen runs that reached the hybrids had R01 and R10 gated
off by manifests that had not changed; each defect below was reproduced from the run's JSON and the
code, and each fix has a fixture of the real-world shape (no test reads a clone). The runs, their
cost and the M0 probe measurements are reported in `docs/m0-real-repo-run.md`.

### Decisions

**E84. Manifest selection follows SwiftPM's `findManifest` (D19, §12.8).** For Swift 6.4, SwiftPM
reads `Package@swift-6.4.0.swift`, `Package@swift-6.4.swift` or `Package@swift-6.swift` (first found)
without reading any tools version. Otherwise it takes the highest `Package@swift-<v>.swift` with
v ≤ 6.4 and reads it only when its declared `swift-tools-version` is above `Package.swift`'s (a
candidate named below 4.0, and a `Package.swift` with no specification, count as 3.1) or when
`Package.swift`'s is unsupported (below 4.0 or above 6.4); otherwise, equal versions included, it
reads `Package.swift`. swift-async-algorithms (`Package.swift` 6.2 beside `Package@swift-5.8.swift`)
and swift-case-paths (6.0 beside 5.9) read `Package.swift` under Swift 6.4, and TD-Review had read the
older file, losing a test target. `ManifestToolsVersion` reads a specification as SwiftPM's
`ToolsVersionParser` does: the first non-whitespace line, label in any case, `<major>.<minor>[.<patch>]`
with optional `-`/`+` suffixes up to `;` or the line's end; below 5.4 only line feeds before it, one
space after `//` and none after the label; if the first line is not a specification, the first
well-formed later line counts when it declares 6.0 or later (below 6.0 is an error).
`ManifestSelection.manifestName(among:text:)` reads the exact-key manifest, or `Package.swift` and the
candidate (both sides in the one `cat-file --batch` call). Where SwiftPM stops with an error (a
malformed specification in either file, or none in the candidate), the package does not load, and
TD-Review keeps the candidate. Among candidates of equal version (`5` and `5.0`) SwiftPM keeps whichever
its directory listing gives last; TD-Review takes the longer spelling, then the name. Amends D19's
selection sentence.

**E85. Settings loops and top-level appends keep a manifest static (D19).** Most Apple and SSWG
manifests end with `for target in package.targets { … target.swiftSettings = settings }`, which
cannot add, remove or re-root a target. `PackageCallFinder` accepts a `for x in <name>.targets` loop
when `SettingsLoop` finds the loop variable used only as `x.swiftSettings`, `cSettings`,
`cxxSettings` or `linkerSettings` (any use) or `x.type` / `x.name` only where they can only be read
(`SettingsLoop.isRead`): a call or subscript argument without `&`, an interpolated value, a `switch`
subject, an initializer value (`let t = x.type`, `if case .test = x.type`), an array element, or a
sequence operand whose neighbouring operators are comparisons, `~=`, `&&`, `||`, `??`, `+` or a
ternary (`=` or `+=` may stand on its left). Anywhere else (an assignment target, a tuple element
such as `(x.name, y) = …`, a prefix, postfix or custom operator's operand, which may be `inout`, the
receiver of a member access or call) the loop is not static; `#if` blocks in the body are not
evaluated. A top-level `<name>.targets.append(<target call>)` or
`append(contentsOf: [<target calls>])`, inside file-scope `#if` blocks or not (swift-argument-parser's
`#if os(macOS)` examples; CL-6), adds its calls to the targets the reader checks like the `targets:`
array; inside a function or a run-time `if` it stays not static, and a repeated name makes the
manifest not static. The loop and the appends sit outside `Package(...)`, so a change to them is
E27's "code outside Package(...)" and gates both hybrids. Amends D19's "loops" clause.

**E86. An unchanged manifest that is not static gates per target (SW-9, EX-3; amends E27).** SW-9 gates a
target whose declaration differs between the revisions; the same manifest text declares the same
targets at both, read or not. When both selected manifests are byte-identical and neither names a
file-reading API, which could make the targets follow the swapped tree (`FileReadFinder`: any use of
`FileManager`, or a `contentsOf:` / `contentsOfFile:` argument of an initializer such as
`String(contentsOf:)`, `Data.init(contentsOf:)` or `.init(contentsOfFile:)`; the same label on a
method, `append(contentsOf:)` or `insert(contentsOf:at:)`, reads nothing), `ManifestDrift` sets no
package-level reason and runs its per-target gates on the
convention layout both sides share (`PackageTargets`), so a `Tests/<T>` directory at one revision
only is still `target-missing`; reading the environment (`ProcessInfo`, `Context`) is the same for
every arm of a run. The overlay swaps the convention test roots and every file under `Tests/`, and a
`.td-review.yml` support target (E59) is swapped too: under the fallback, production roots are the
convention `<source dir>/<Name>` directories other than declared support ones, so a support root
no longer reads as overlapping production. No manifest says which test targets depend on a declared
support target, so every convention test target does, as in the classification (D19's convention,
`conventionTestModules`): a gated one (`target-missing` when its directory exists at one revision only,
`root` when the source directory changes) gates every test target `support-declaration`, and a repair
exclusion in it requeues them all. A test-support target outside `Tests/` that is not
declared stays at the production revision, consistent with the classification, which already calls
its paths production; the header says so ("the manifest is not static but is the same at both
revisions …"). The status detail says "package-level manifest difference (SW-9)" only for a
difference: a changed manifest that is not static reads "the manifest is not static (D19) and changed,
so its declarations cannot be compared", and an unchanged one reading files "manifest not comparable
(SW-9): the manifest reads files, …" (`ManifestDrift.packageLevelDetail`).

**E87. A trivia-only changed line maps to no symbol (CL-7, WL-1; amends E44).** A doc comment on a
member sits outside the member's span, so editing it mapped to the enclosing type and linked every
test naming the type (swift-argument-parser #933, swift-service-lifecycle #250, swift-http-types
#155), while the same edit above a file-scope type mapped to nothing. `SwiftDeclarationIndex` now
records the lines that hold part of a token in that revision's parse (every line of a multi-line
string literal included; a line inside a block comment is not one). Symbols are computed per run of
changes (`LineHunk.runs`, each `LineRun` placed on both sides): a changed line holding only comments
or whitespace maps to nothing, and a run with no code line on either side maps nothing, so such a
hunk stays in the hunk view, unlinked. A run with code on one side only maps the other side through
its insertion point, so code replaced by a comment (`validate()` → `// validate()`), or a comment by
code, maps on both sides as a pure deletion or insertion would. A comment delimiter can also change
unchanged lines: `/*` and `*/` lines added around code, or removed from it, change no code line
themselves, so every unchanged line that is code at one revision only maps on both sides to the
innermost declaration holding it there, and counts for the hunks before and after it (both, when the
delimiters fall in two hunks). A block comment's own lines, edited or added whole (a `/** … */` doc
block), still map to nothing. `SwiftChangedSymbols.symbols(of:base:head:)` therefore takes a file's
hunks together.

**E88. A hybrid with nothing to run is not swapped in (EX-2, SW-8).** When no row is meaningful in a
hybrid (a production-only PR: every row Unchanged), `enter` records the arm as ran with no tests and
the detail "no row is meaningful in R01, so its test tree was not swapped in (EX-2)", without the
swap, the repair build or an overlay summary; the partner's selection run then finds its own tree on
disk and does not rebuild (swift-service-lifecycle #265 spent two extra incremental builds).

**E89. SwiftPM's temporary paths are scrubbed (NFR-1).** A manifest that does not compile makes
SwiftPM print `'<package>': Invalid manifest (compiled with: [...])`, the whole compile command with
a fresh `TemporaryDirectory.XXXXXX` per run; two runs of swift-custom-dump #166 differed in 221 lines.
`SwiftBuildLogParser` drops the `(compiled with: …)` part (the manifest's located errors carry the
evidence), and `RunPathScrubber` rewrites SwiftPM's directory component, `/TemporaryDirectory.` plus
the six letters or digits SwiftPM's `createTemporaryDirectory` draws, to `/TemporaryDirectory.<tmp>`
in everything it scrubs. A name of another shape keeps its spelling: a helper file
`TemporaryDirectory.swift`, `TemporaryDirectory.Helper.swift`, or an identifier such as
`TemporaryDirectory.create()` (no `/` before it). Both scrubs, the run's `<run>` and this one, run
before a log is bounded (NO-2's 4 KiB tail): `PackagePaths` carries the run's scrubber in
`SwiftWorkspace`'s failure logs, `SwiftArmRunner`'s console and `XCTestResultReader`'s crash logs, so
a cut never starts inside a per-run path and leaves a fragment no later scrub can match.

Recorded, not changed: under the D19 convention fallback a non-Swift file under `Sources/<T>` (swift-system's
manifest-excluded `CMakeLists.txt`) was production and got an unlinked hunk, since a fallback cannot
read `exclude:` (fixed by E99); a head that did not build (R11 build-failed) had no run-level finding of its own,
since §7.7 has no rule for it (only B1 for the base), so its rows were Indeterminate and only the arm status
said why (fixed by E100: the headline states it first, and its rows name the failed build).

## Open defects from the real-repository run

**E90. A `#fileID`-spelled issue path names the test file it identifies (NO-2, NO-3; amends E8).**
In Swift 6 language mode `#file` is `#fileID`, so an XCTest helper taking `file: StaticString = #file`
reports `<Module>/<File>.swift` (swift-async-algorithms #451's `AsyncAlgorithmsTests/TestDebounce.swift`),
and a Swift Testing location whose file path is not under the reported package root falls back to its
file ID. E8 compared the path with the test's file verbatim, so a failure inside the body read
`outside` and the row N1i instead of N1. `FileIDIndex` now holds each revision's test-target Swift
files by module (the side's own layout and paths, IN-6), and `FailureSiteLocator` reads a path as the
package path it names when it has exactly two components, the first is the test's own target module,
the path is not itself a test file's package path, and exactly one Swift file of that target has the
name; the test's declaring file is read the same way. Anything else keeps its spelling: relative and
absolute paths go through the package root as before, another module's file ID (a test-support target,
production) is not the test's file. Swift compiles no module that holds two files of one name, so where
TD-Review sees two in a target (`Tests/T/A.swift`, `Tests/T/Nested/A.swift`), SwiftPM leaves one out, for
instance by a computed `exclude:` in a manifest that is not static (D19; a literal one is read, D25). The name then
means the file that is known to be compiled, since the test ran (#38, #48): the one that declares the test, when
exactly one file does, or the one that declares an assertion helper that test folds (E106). Otherwise the name stays
as spelled. When each file that declares the test has the name, it is the test's own file whichever was compiled, so
the failure reads `assertion` or `setup` when its line is that in every one of them, and `outside` when they
disagree. For a test in a third file the failure reads `outside`, which is right whichever file was compiled, except
in its class's setup code there. A file that the target reaches by several directory paths is one file with one name
(D20), and a path or file ID that means it, in a runner's location or a compiler's diagnostic, reads as that name
whichever path the build used. The resolution happens where the readers build a location (`XCTestResultReader`,
`SwiftTestingOutcomeMapper`), so the evidence location (NO-2), the setup check, the run result's file
that EX-9 and ID-3 match on, and the stream reader's no-inventory warning all see the package path.
WL-1's `[stack]` linkage (`StackLinker`) compares frame paths with production hunks; the Swift profile
feeds it no frames (E4, E45), and a file ID it might carry would name another module, so it is unchanged.

**E91. One notion of a static manifest (D19, SW-9; amends E27 and E86).** E27 also called a manifest
not static when it named `FileManager`, `ProcessInfo` or `Context`, while the layout read the targets
of any manifest `ManifestReader` accepts, so swift-async-algorithms #451 (whose only dynamic code is
`if Context.environment["SWIFTCI_USE_LOCAL_DEPS"] == nil { package.dependencies += […] } else { … }`)
had a header saying both "targets read from Package.swift without running it" and E86's "the manifest
is not static but is the same at both revisions …", an overlay that swapped its three `Sources/`
support roots, and, had the manifest changed, every hybrid cell gated although its targets were read.
A manifest is now static exactly when `ManifestReader` reads its targets (D19, E85), which is when
`SwiftPackageLayout.parse` gives a manifest layout: `ManifestDigest.isStatic` is that reading, so the
layout and its header line, the overlay (`PackageTargets`, built from the layout) and `ManifestDrift`
share one answer; the identifier test is gone. Reading the environment (`ProcessInfo`, `Context`)
changes neither whether the targets were read nor whether they can be compared: every arm of a run
builds with TD-Review's own environment (since E116, the same list of it) and runs its tests with `SwiftDeterminismControls.testEnvironment`,
and a workspace is an export with no `.git` (`Context.gitInformation` is nil in every arm), so the
manifest computes the same from them in every arm. A file-scope `if` (on the environment or anything
else) keeps the targets read when its branches leave `.targets` alone apart from E85's settings loop;
one that appends a target (swift-case-paths' `if ProcessInfo.processInfo.environment["OMIT_MACRO_TESTS"]
== nil { … package.targets.append(…) }`) stays not static, since which branch runs is not evaluated.
Such a block is compared as code outside `Package(...)` (E27), except dependency statements
(`DependencyStatements`), which are left out as `Package(dependencies:)` is: `P.dependencies += e`,
`= e`, `.append(e)` or `.append(contentsOf: e)`, `P` the name bound to the one `Package(...)` call,
or a file-scope run-time `if` / `#if` block every branch of which holds only those (or such blocks),
when the whole item, its run-time condition included, holds no closure, no call to a function named
in lower case with no receiver (a `#if` condition such as `os(Windows)` is not a call), no use of
anything the manifest itself declares that runs its own code (`ManifestDeclarations`), and references
`P` only as those receivers (a member name such as `.package(url:)` is not a reference). The manifest's
own code is any function, operator function or subscript it declares, any type (whose initializers,
members and lazily initialized static properties run code), any member of a type or extension, and a
computed or property-wrapped file-scope variable, however the statement reaches it: through a receiver
(`Deps.local()`), as an implicit member (`[.local()]`), by an upper-case name (`Local()`), with no call
(`+= localDependencies`), or as the statement's own `+=` or `append`; such a function may hold E85's
settings loop, which leaves the targets read, so a statement that reaches it would otherwise change
every target's settings unseen. A stored file-scope variable is not: a manifest is top-level code, so its
initializer ran at its declaration, which is compared as outside code, and `+= remote` changed to
`+= local` (two stored arrays) still gates nothing. SW-9 keeps the production revision's manifest and
`Package.resolved`, so a requirement never reaches a hybrid from the other revision, and a test target's
own dependency (`.product(name:package:)`) is part of its call and still compared. Every hybrid cell
is HARNESS-INCOMPATIBLE (package-level), in this order, when a revision has no manifest; when the
targets were not read at a revision and the texts differ (E86's "the manifest is not static (D19) and
changed"); when either manifest names a file-reading API (`FileReadFinder`), whether or not its
targets were read, since what it declares (settings and package arguments, the targets too when they
were not read) may follow the tree it is evaluated in, the swapped one in a hybrid ("manifest not
comparable (SW-9): the manifest reads files, so its declarations may follow the swapped tree (D19)";
E86 said "targets"); and, the targets read at both, when the tools version, a compared `Package(...)`
argument or the remaining code outside the call differs (E27). Otherwise the targets are compared one
by one: on the read layouts, or, when neither was read and the texts are identical, on E86's
convention layout. E86's header line now prints only in that last case
(`SwiftMatrixPipeline.manifestDisclosures`), beside the layout's convention line, never beside
"targets read from … without running it". For #451's shape a change to a test target gates that target
(and E27's propagation), a new test target is `target-missing`, a swift-collections bump in the
`Context` block gates nothing, and a change to the availability-macro constants every target uses is
still "code outside Package(...)".

**E92. The provenance names only the runs and swaps that happened (EX-2, EX-6; amends E86 and E88).**
A hybrid E88 skipped (no row meaningful in it) still got EX-6's sentence "R01 ran 0 test(s), the rows
meaningful in it (EX-2); R11 ran the same selection, and those rows compare its selection cells", and its
partner a "selection run for R01: 0 test(s)" line and an empty `selection` in the JSON (swift-argument-parser
#933, swift-system #367, swift-log #496, swift-log #522's R10); in #367 E86's line also said "the hybrids
swap the test roots found by SwiftPM convention" though neither had. A skipped hybrid now records no
selection, its partner reruns nothing and records none, and `HybridSelectionDisclosure` reads a hybrid
that ran with no selection as skipped: "R01 was skipped: no row is meaningful in it, so its test tree was
not swapped in, no test ran in it and R11 ran no selection for it (EX-2, EX-6)"; its status detail (E88) is
unchanged. E86's line is printed only when some hybrid had its test tree swapped in (a repair state was
recorded for it, which a skipped hybrid, a submodule in the overlay and a failed overlay never have), and
names it: "the hybrids swap" for both, "R01 swaps" for one. A hybrid that was swapped in but whose
meaningful rows all had a cell from repair (DNC, EX-4) or a gate (HARNESS-INCOMPATIBLE, SW-9) ran nothing
either (swift-algorithms #224: twelve New tests that did not compile on old code read "R01 ran 0 test(s),
the rows meaningful in it"): its partner no longer swaps its own tree back and rebuilds to run an empty
selection, and the line counts the rows from the hybrid's own results: "R01 ran none of the 12 row(s)
meaningful in it (EX-2): 12 read DNC after repair (EX-4), so R11 ran no selection for it (EX-6)". A
selection that left some meaningful rows out the same way says how many ran and why the rest did not
("R01 ran 3 of the 6 row(s) meaningful in it (EX-2); the other 3 were not run: 2 read DNC after repair
(EX-4) and 1 read HARNESS-INCOMPATIBLE from a gated target (SW-9); R11 ran the same selection, …"); with
`--hybrid-full` the count is of the rows of its test tree. A selection that left none out keeps EX-6's
sentence when the partner ran it. The partner's clause reads the partner's own result: "R11 ran the same
selection, …" only when it recorded the selection (`runPartnerSelection` does so only for a partner that
ran its own tests; EX-10's later fingerprint check may mark it INFRA, and it still ran the selection) and
its tree was written back; a partner whose tree did not rebuild has every selection cell INFRA ("R11 did
not rebuild with its own test tree written back, so it ran no selection for it and those rows read
INFRA in it (EX-6)"); and a partner that did not run its own tests, which does not stop the other
hybrid (R11 build-failed leaves R01 to run beside R00), is named with its status ("R11 is build-failed,
so it ran no selection for it (EX-6)"), in place of the sentence in both the full and the partial form. What
those rows read is said from both arms' final status, the condition `MatrixBuilder` applies: "…, and those rows
compare its selection cells" only while neither arm is marked INFRA by EX-10's fingerprint check
(`SwiftMatrixPipeline.comparability`, the one step that changes an arm's status after a selection is recorded;
R00, when it ran, is its reference and is never marked, so the reachable pair is R01 and R11). A partner
marked INFRA after its rerun has every cell INFRA: "R11 ran the same selection, but it is infra (EX-10), so
those rows read INFRA in it, not its selection cells (EX-6)". Beside a hybrid marked INFRA the partner's cells
for those rows come from its full run: "R11 ran the same selection, but R01 is infra (EX-10), so those rows
read INFRA in R01 and R11's full-run cells, not its selection cells (EX-6)", and a not-rebuilt partner's
clause ends the same way after a semicolon; with both marked, "…, but both arms are infra (EX-10), so those
rows read INFRA in both (EX-6)". `PartnerClauseFingerprintTests` runs `comparability` and `MatrixBuilder` and
checks each clause against the row's R11 cell. The partner's own entry reads the same answer: `SelectionRerun` (TDReviewCore/Matrix) reads a pure arm's result
as `ran` (a selection recorded, its cells from a run), `notRebuilt` (a selection recorded, every cell the
swap-back INFRA `SelectionRerun.swapBackFailure` writes) or `noSelection` (no selection: the hybrid skipped or ran
nothing, the partner not run, build-failed or INFRA before it), and the header's partner clause, the
provenance's arm line and the JSON arm entry all take it from there. A real run's R00 had printed
"selection run for R10: 358 test(s) (EX-6)" beside the clause "R00 did not rebuild with its own test tree
written back, so it ran no selection for it and those rows read INFRA in it": the line read the recorded
selection, which the pipeline keeps, since the INFRA cells are the rows' R00 cells. Now `ran` prints that
line (a partner EX-10 marked INFRA afterwards included), `notRebuilt` prints "no selection run for R10: R00
did not rebuild with its own test tree written back, so its 358 selection test(s) read INFRA (EX-6)", and
`noSelection` prints nothing; the JSON arm entry of a pure arm carries `selection` only for `ran` (a hybrid's own
selection is always written), so a document never says a selection ran that its `disclosures` say did not.
A not-rebuilt partner's cells for those rows still read `run: selection`, with the swap-back INFRA and the
full run's cell as `full_run`: `run` names the EX-6 slot the row's cell fills, and an INFRA cell there says
the rerun did not happen, so the findings still treat the row as selection-dependent. The schema's `Cell`
description and the arm `selection` description say that such a cell has no arm `selection` to join to.
The text, the Markdown comment (which reuses the provenance) and the JSON's `disclosures` and
`selection` fields all read from these, and the wire model is unchanged (`selection` was already optional; only those two
descriptions changed, and the schema is regenerated).

**E93. The temporary-directory root reads `<tmp>`, and a failed build's log is stated once, on its arm
(NFR-1, NO-2, RP-5; amends E53 and E89).** E89 made two runs on one machine byte-identical, but the
DNC(target) log of swift-custom-dump #166 still named the machine's temporary-directory root
(`"-vfsoverlay", "/var/folders/wg/…/T/TemporaryDirectory.<tmp>/vfs.yaml"`), which differs from one
macOS user to the next (`/tmp` on Linux). `TemporaryRoot` reads the root from `TMPDIR` and
`NSTemporaryDirectory()` (on macOS the latter need not follow the former, E15), each without its
trailing slash, with and without `/private`, and resolved through its symbolic links (`/tmp` →
`/private/tmp`); `/` and an empty value are no root. `RunPathScrubber` replaces it with `<tmp>` after
the run's scratch directory (which lies under it, so `<run>` keeps precedence) and before SwiftPM's
`TemporaryDirectory.` suffix, and `PackagePaths` applies the same scrub, with or without a run, so it
happens before NO-2's 4 KiB bound and a cut never starts inside a machine path:
`<tmp>/TemporaryDirectory.<tmp>/vfs.yaml`. Only a whole path prefix is replaced: a path starts there
(nothing that can belong to a path, a letter, digit, `_ - ~ + @ . /` or the `>` of a placeholder,
stands before it; or a file URL's `file://` does, as Foundation prints `NSURL=file:///var/…/T/x` and a
test's `temporaryDirectory` URL; or a response file's `@` or a one-letter option glued to its value,
`-L`, `-I`, `-F`, `-o`, itself standing after a character no path holds, as a compiler or linker prints
`'-L/var/…/T/lib'`), and it ends there or a `/` follows (a period followed by no name character ends it
too), so with the root `/tmp` `/Users/me/tmp/x`, `Tests/T/tmp/F.swift`, `/tmpfiles`, `/tmp.d`,
`<run>/tmp/home`, `my-x/tmp/a`, `me@/tmp/c` and `http://host/tmp/a` keep their spelling, while
`file:///private/tmp/a` reads `file://<tmp>/a` and `-L/tmp/x` reads `-L<tmp>/x`. Toolchain and SDK paths (`/Applications/Xcode.app/…`) are kept: they name the toolchain the
arm's fingerprint already records (EX-10), not a per-machine scratch location. (Under the home directory
their start reads `<home>`, E114.)
The same failed-manifest log was copied into every row: 110 R11 cells of about 2.7 KB each in #166.
NO-2 asks for diagnostics on a DNC cell and a bounded log only for CRASH, TIMEOUT and INFRA (as
`CellResult.log` already said), so `MatrixBuilder` now gives a build-failed arm's DNC(target) cells the
build's diagnostics and no log, and the arm entry carries the log once as `build_log` (optional; E53
had kept build logs out of the document, and now keeps only raw per-test results out). Cells a test run
or repair gives (EX-4) keep their own evidence. RP-5's schema goes to 1.3: under E53 this is an
addition, since the cell's `log` was always optional and stays in the schema; a consumer that read a
DNC(target) cell's log finds it under `header.arms[]` with the cell's arm key. The text report and the
Markdown comment never printed logs and are unchanged. A rerun of #166 at this decision wrote
827,773 bytes (v2: 1,082,261), and two runs, the second with `TMPDIR` pointing at another directory so
that SwiftPM's temporary directories lived there, were byte-identical (`cmp`).

**E94. Per-arm timings in a separate block (NFR-1, NFR-15, SM-8; gap 8 of the real-repository run).**
The report had no timings, so NFR-15 (Tier 2 wall-clock against a cold head `build + test`), SM-8's cost
multiplier and the M0 cost study could only be read from a driver script's `date +%s`. `td-review pr` now
times its phases with a monotonic clock (`RunClock.monotonic`, `ContinuousClock`, which keeps counting
while the machine sleeps; `MatrixRequest.clock`, so tests inject a ticking one). `SwiftWorkspace` times
each `swift build` process, `SwiftArmRunner` each `swift test` process by channel and by what it was
for (a channel's run, an EX-9 rerun, an EX-5 repeat), and `SwiftMatrixPipeline` the export, EX-10's
resolution, the swaps, compile repair as a whole, the classification, the findings and the total. Each
phase is booked to the arm whose test tree it served (`ArmTiming`): `export` and `resolution` (pure
arms); `swap`, writing the tree (a hybrid's overlay with EX-3's submodule check, or a pure arm's tree
written back), without the build that follows; `build`, the first entry into the tree, compile repair's
rounds included (EX-4), its count the `swift build` processes (the `--show-bin-path` query included)
and `repair_rounds` the rounds that excluded files; `rebuild`, the re-entry builds after a swap back
(EX-6's selection run, EX-5's repeats); `tests`, the arm's own run per channel (the whole tree for a
pure arm, the selection for a hybrid); `selection_tests`, a pure arm's runs of its partner's selection
(EX-6); `reruns`, EX-9's processes (each test alone, and the rest together again); `repeats`, EX-5's.
SM-8's head build+test is R11's `resolution` + `build` + `tests`: R11 builds in a fresh workspace with
an empty build directory, though SwiftPM's shared caches are warm from R00 (repositories are not
fetched again), so "cold" means a fresh build directory, not an empty cache; its export, reruns,
selection runs, re-entry builds and repeats are left out, since a plain `build` + `test` of the head does
none of them. It is absent when R11 did not build and run its tests (its status after its own run:
EX-10's later comparability check changes nothing it cost). The multiplier is the total ÷ head
build+test, the total running from the start of the run to the finished report, classification and
findings included (NFR-15 compares the whole `td-review pr` wall-clock), the workspaces' removal and the
rendering excluded. No static provider (NFR-20) and no coverage (SM-8's instrumented figures) exists
yet, so it is SM-8's figure without coverage.
NFR-1 puts timing in a separate block, so `RunTiming` lives only in `MatrixReport.timing`: nothing in
an arm, row, key or fingerprint carries a duration. The text report prints the block after the
warnings, behind a blank line, from the line `Timing (wall clock, which differs from run to run, so it
stands apart from the report above, NFR-1):` to the end: a line per arm with the phases that ran, then
classification, findings and other (what no phase accounts for: the toolchain probe, keying, the
repeat requests, the report), the total, the head build+test and the multiplier; the Markdown comment
ends with the same lines in `<details><summary>Timing</summary>`, after A.2's footer; the JSON writes a
top-level `timing` object (`total_seconds`, `classification_seconds`, `findings_seconds`, optional
`head_build_test_seconds` and `multiplier`, and `arms[]` with each phase's `seconds` and `times`, the
channels sorted), which sorted keys put last; seconds are rounded to the millisecond, the multiplier to
two decimals. A report built outside the pipeline has no timing and prints no block, so Appendix A's
goldens are unchanged. Two runs of the same commits are compared on everything except the block (`jq
'del(.timing)'`; the text up to the blank line before the heading; the comment up to the timing
`<details>`), as the tests do (`TimingStrip`). The addition joins E93's schema 1.3 (both land in the same
increment, before any 1.3 document was published); the property is optional, so a 1.3 reader that does
not know it loses nothing else. On swift-log #522 (Tier 2, a debug build of TD-Review) the block read R00
13.3 s, R01 12.6 s, R10 nothing ran (skipped, E88), R11 20.8 s, findings 23.0 s (the debug build's
linkage), total 79.3 s, head build+test 12.8 s, multiplier 6.19×: one observation, not a corpus figure.

**E95. Supervision measures time on a clock that stops while the machine sleeps; the timing block says
how long a run slept (SW-20, EX-9, NFR-7, NFR-1, NFR-15; amends E16 and E94).** `SupervisedProcess`
read the watchdog's inactivity, its 30 s grace period and its 1 s scan interval from `Date()`, the wall
clock. A sleep freezes the test and build processes with the machine, so on wake they had "printed
nothing" for the length of the sleep: swift-argument-parser #933's first v3 run (723 s asleep) read 82
R11 cells NOT-RUN and one FLAKY(1/3) after 65 EX-9 reruns, and a swift-async-algorithms #451 text run
booked 1,031.6 s to R00's rebuild after the swap back, killed it and read its selection INFRA; awake
reruns read none of that. Every deadline in process supervision is now read from a `SupervisionClock`
(TDReviewCore/Process), by default `.awake`, Swift's `SuspendingClock`, and kept by `Watchdog`, a value
type that takes the clock's readings (the scan, the timeout that kills the descendants, the grace
period that kills the session), so it is tested with an injected clock: `WatchdogTests` stalls the
supervision clock for 2.5 s of a command's 3 s of silence under a 1.5 s timeout and the command is not
killed (with `Date()` it is, and the test fails). The Swift runtime reads `SuspendingClock` from
`CLOCK_UPTIME_RAW` on Darwin (`mach_absolute_time`, which stops while the machine sleeps) and from
`CLOCK_MONOTONIC` on Linux (which does not count a suspend), and `ContinuousClock` from
`CLOCK_MONOTONIC_RAW` (`mach_continuous_time`) and `CLOCK_BOOTTIME`, which do; all four are monotonic,
so a clock change cannot fire the watchdog either. On Darwin this was checked against
`clock_gettime_nsec_np` (macOS 27.3, Swift 6.4: the two clocks agreed with `CLOCK_UPTIME_RAW` and
`CLOCK_MONOTONIC_RAW`, about 838,000 s apart since boot, the time the machine had slept); the Linux
mapping is the runtime's and was not run here. The watchdog still counts every moment the machine is
awake, a dark wake included, so 120 s of silence while awake is inactivity as before (E16). Nothing else
in supervision measures a deadline: `ProcessSession` only lists and kills, `CleanupRegistry`'s pause
before its second removal pass and its parking are sleeps, not measurements, `SwiftArmRunner`,
`SwiftWorkspace` and `CutoffResolution` pass their timeouts to the request, the supervision loop's
0.2 s poll is a sleep, and the two other `Date` uses are not timeouts: the repair's modification
time on touched sources is a file time (`SwiftWorkspace.touchRemaining`) and EX-10's cutoff a calendar
day (`ResolutionCutoff`).
E94's timing block keeps `ContinuousClock`, since NFR-15 compares wall-clock figures, so a sleep stays
inside the phase that was running and the total. To make it visible, `RunClock` also reads the
suspending clock (`RunClock.awake`; a test clock without one reports nothing), the pipeline marks both
at the start of the run, and when the continuous clock's elapsed time exceeds the suspending clock's by
more than 1 s (`RunClock.suspensionThreshold`; on both systems the two differ only by the time asleep,
and the block prints tenths of a second) `RunTiming.suspendedSeconds` records the difference. The text
block prints it after the total, "asleep 723.5 s of the total: the machine slept during the run, and the
phases running then count it; the watchdog does not (SW-20, E95)", the Markdown comment's `<details>`
the same line, and the JSON's `timing` object an optional `suspended_seconds` (to the millisecond),
absent for a run that did not sleep. Like E94's block this joins schema 1.3, unpublished when both
landed, as an optional property; `docs/schema/td-review-pr.schema.json` is regenerated and Appendix A's
goldens, which carry no timing, are byte-identical. The sleep is not attributed to a phase: a phase
sees only the continuous clock, and the line says the phases running then count it.

## Planted fixtures (M0)

§13.3's planted-defect arm and planted property-test fixtures, which M0 commits: fixtures that
falsify each rule, never rates (§13.1). `docs/conformance/planted/catalogue.json` lists every fixture
by family (U, N, M, S, X, other, property) with what it plants, what its control changes and the
rows each must show; three are built end to end so far (`n1-new-test-file`,
`sw9-test-declaration-only`, `pbt-throw-dropped`) and pass against this build.

### Decisions

**E96. Planted fixtures are committed trees with an answer key, each with a control (§13.3, §13.1).**
- *Format.* One directory per fixture under `docs/conformance/planted/<id>/`: a `base/` tree, one
  directory per variant with a `head/` overlay and an optional `base/` overlay, and `expect.json`
  (format 1). Overlays keep a fixture's diff readable as the files that change; deletions are listed
  in the key (`delete_at_head`). Both commits use a fixed author, committer and date, so the SHAs are
  the same on every run (NFR-1). Nothing there is built or linted with the root package: SwiftPM reads
  `Sources/`, `Specs/` and `Tests/` only and SwiftLint is limited to them; doc-lint reads the fixtures' Swift
  sources like the inventory fixture's (E82), so they carry no requirement IDs.
- *Answer key.* Per variant, the rows by `Module/Suite/name()` with class, primary, level, cells
  (exact labels, or a prefix ending in `*`), the assertion direction (CL-3, SW-16), rules that must
  fire and must not fire, flags, annotations that must and must not appear, and substrings of a
  finding's why_benign and escalation (so a WL-1 raise is checked for the hunk it names); the run
  findings; header disclosures that must and must not appear, and disabled rules. An absent field is
  not checked, and an unknown key is an error, so a typo never weakens a fixture silently. Absence
  checks are what let a control falsify an annotation or a disclosure (TQ-2's `fixed-seed-committed`,
  E40's `S4 excluded`, E98's first-library line, SW-1's dropped-error line).
- *Falsifying by construction.* Every fixture names the rules it falsifies, and each must fire in
  one variant and be forbidden in another (a control: the same fixture with the planted defect
  removed), or, for an escalation such as N3's, be primary at two levels. `PlantedFixtureLint` checks
  this, that every rule ID exists in the §7.7 table, that no key expects a rule M1 disables (C1a, C1b,
  C5; listed instead under `disabled`) or one XCTest rows lose on an `xctest` row (U6, U7, U9, N5, X5,
  §12.10), and that the prose passes the FI-9 deny list. `PlantedFixtureFormatTests` runs it on every
  directory in `swift test`, and checks that the catalogue gives every enabled table rule a fixture
  and every other one a reason, and that its implemented entries are exactly the committed fixtures.
  Once every fixture was committed, the catalogue's prose and rows became generated from the keys,
  so they cannot drift from what is checked: `PlantedCatalogueGenerator` (in the test target) makes
  `catalogue.json` and the README's counts and fixture tables from each fixture's `expect.json` plus
  `catalogue-source.json`, which holds only what a key cannot (the family and fixture order, notes,
  planned entries with their whole entry, the unreachable and expected-disabled rules, and the
  README's two short phrases per fixture). `PlantedCatalogueDocumentTests` compares both with the
  committed files byte for byte, and `TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue`
  rewrites them, as the other goldens are rewritten; the README's block lies between `generated`
  markers. A known gap's mismatch lines are copied from the mismatch lines a run of the harness reports.
- *Harness.* `PlantedArmTests` (`TD_REVIEW_E2E=1`) takes every variant of every fixture, sorted, commits
  it into a temporary repository (`GitFixture`), runs the real `td-review pr --format json` (`CLIRun`; the
  binary built next to the test bundle, or `TD_REVIEW_BIN`) and compares the report with the key
  (`PlantedCheck`, whose comparison `PlantedCheckTests` falsifies in turn). `TD_REVIEW_PLANTED` limits a
  run to the fixtures it names (comma-separated ids).
- *Known gaps.* Where the PRD's behaviour is not built (SW-16b's directions and NO-6's labels, both
  gated on VA-9; SW-15's P1 property markers; TQ-2's checks), the key still states the PRD's
  behaviour and carries `known_gap`, which lists the exact mismatch lines this build produces. The
  harness expects those lines as a known issue and checks every other line of the key as usual, so a
  gap never hides a regression it does not name; a listed line that stops occurring fails, and the
  test fails once the build matches and the gap is removed. A rule out of this build's reach gets a reason
  in the catalogue instead of a fixture: Z1 (FI-5 shows no combination reaches it), suppression-added
  (a TK-3 provider item; no provider runs before M2), expectation-rerecorded rows (CL-4, M3).
- *Property fixtures.* They pin swift-property-based with `exact: "2.0.1"` and commit its
  `Package.resolved` (revision `7d405e7`); 2.0.1 is the last release in SW-1's affected range, so the
  thrown-error fixture reads PASS on purpose, with §12.10's disclosure. Resolution fetches the pin, so
  these fixtures carry the `network` gate and also need `TD_REVIEW_NETWORK=1`. `#expect(try f() == x)`
  inside a `propertyCheck` closure compiles only when the closure is written `number throws in`:
  the closure's throwing is not inferred from a `try` inside the macro's argument (Swift 6.4).
- *What the first runs showed.* All three fixtures matched on their first run, with the debug and the
  release binary (about 30 s per variant). The SW-9 fixture confirms per-target gating: the changed
  test target's R01 and R10 read `HARNESS-INCOMPATIBLE(GaugeTests: target-declaration (SW-9))` while
  a sibling test target whose declaration did not change keeps ordinary hybrid cells, though both
  are Support-affected under the manifest change.
- *Independence.* §13.1 asks that whoever seeds defects not be a tool author. These fixtures are
  written by the tool's authors, so they serve falsification and regression only; the enriched and
  random-sample arms keep their own independent answer keys.

**E97. A repaired file's DNC cell keeps the compiler's diagnostics (EX-4, X3, E46).** Repair used to
keep only the file and line of each error it excluded a file for, and the DNC cell carried a fixed
EX-4 message, so X3's diagnostic hunks found no names and X3 was never raised to suspicious in a real
run (`x3-removed-with-api`, unlinked variant). `WorkspaceState` now records each excluded file's
messages per line over every round, and the DNC issue's `details` are the diagnostics on a line of
the test's own span or its context (`DNCContextFinder`'s spans, the ones that decide DNC(unit)), by
line then message, each `path:line: message`. The issue's message, location and order are unchanged,
so clustering (E48) and the renderers read as before; the JSON document carries the details.
`SwiftDiagnosticNames` reads an issue's message and its details, a detail without its
`path:line: ` prefix, so a quote in the test file's path pairs with nothing. A DNC(collateral)
cell has no diagnostic in its spans, so its details are empty.
- *References, not quoted words.* A diagnostic quotes more than what it is about, and a hunk is
  named by its innermost declaration, so an insertion into `Price` is named `Price` (E44). Read as
  bare names, `type 'Price' has no member 'legacyTotal'` named the hunk inserting another member into
  `Price` too, and a new test linking that hunk kept X3 at note; `cannot convert value of type 'Int'
  to expected argument type 'Money'` named a hunk inserting a member into `Money`, and X3 was raised
  naming it; argument labels (`extra argument 'rate'`) named any changed symbol so spelled. Each
  quoted span is now read by the words before it. After `type` it is a type in context, never a
  reference, but it is the container of the message's member references when it is the message's
  only type; `cannot find type 'X' in scope` refers to `X`. After `member`, `method`, `property`,
  `subscript` or `case` it is a member, a reference only with that container, matched against
  symbols of that name in that type (`'init'` as the type's initializer): without one, as in `no
  exact matches in call to instance method 'append'`, it could be any type's member, a library's
  included, so it names nothing. After `argument`, `parameter`, `label(s)`, `module`, `have` or
  `expected` it names nothing, and neither does a keyword. Any other span is a name on its own,
  matched by name as E45's references are. A conversion or labelling error therefore names no hunk
  and X3 stays note, which E46 already does when the diagnostics name nothing.

**E98. §12.10's first property-test library line (VA-9 (d), SW-9).** §12.10 discloses that a
repository's first property-test library, added as a new test-only dependency, gates its test
target, "shown when an R01 cell is HARNESS-INCOMPATIBLE for this cause"; it was not built
(`pbt-first-library`). `PropertyTestLibrary` reads both manifests' syntax (never run, D19). A target
carries the library when its head declaration names a library product, and SW-9 gates it for its
own declaration (`target-declaration`, or `target-missing` for a target head adds). The cause
targets are the test targets that carry it, and the gated test targets that depend on a
test-support target (SW-10) that carries it, since SW-9 gates those for it too (generators often
live in test support). The cause needs a base whose manifest names no property-test library
anywhere (a `.package`, a library product, dependency statements included) and none of whose tests
D16 reads as randomised, whatever library supplies `propertyCheck`: a base that already has property
tests is not getting its first. A package-level gate is a different cause. The line names the
targets with such a gated R01 cell, after the hybrid selection lines.
- *Recognising the library.* It is the one whose `propertyCheck` D16 reads, swift-property-based.
  A `.product` is the library's when its name is the library's product, `PropertyBased` (which a
  fork or a vendored copy keeps), or its `package:` is the library's identity (or a registry identity
  ending in it), or names a `.package` declaration of the same manifest that is the library: one
  whose URL's, path's or registry ID's last component is the identity, or whose `name:` is the
  library's own package name, `PropertyBased`; that declaration's identity and `name:` are both
  names a product may use. A library that provides a `propertyCheck` under another product and
  package is not recognised: D16 still reads its tests as randomised, but the line is not shown.

## Recorded defects from the real-repository run

The two defects E89 recorded and left unchanged (`docs/m0-real-repo-run.md`, items 4 and 5).

### Decisions

**E99. Under the convention, a file SwiftPM would not build is `other` (IN-6, D19, CL-7, WL-4; amends D19
and D24).** The convention layout (a manifest that is not static, or a revision with no manifest) classed
every file under `Sources/`, `Source/`, `src/`, `srcs/` and `Plugins/` production, whatever its kind. So
swift-system #367's `Sources/System/CMakeLists.txt`, which its manifest excludes through a variable
(`exclude: filesToExclude`), read production and got a hunk with no symbols that no row could link (WL-4,
E51), while the same file under a static `exclude:` reads `other` (D19). A fallback reads no `exclude:`,
`resources:` or `plugins:` of the targets there (D25 reads literal lists of test targets only), so it cannot tell an
excluded file from a declared resource or a plugin's input. It now classes such a path the way SwiftPM's own file rules
would with no declaration (`SwiftPMFileRules`: `TargetSourcesBuilder.computeContents` and `FileRuleDescription` for swiftbuild on
macOS, E26). A path is production when it is:
- a source (`swift`, `c`, `m`, `mm`, `cc`, `cpp`, `cxx`, `s`, `S`);
- a header (`h`, `hh`, `hpp`, `h++`, `hp`, `hxx`, `H`, `ipp`, `def`), a `modulemap` or an `apinotes` file;
- a resource SwiftPM processes without being asked (`nib`, `xib`, `storyboard`, `xcassets`, `xcstrings`,
  `xcdatamodeld`, `xcdatamodel`, `xcmappingmodel`, `metal`, `xcprivacy`), or any file in a `.lproj`
  directory;
- inside a directory with one of those resource extensions (an opaque resource);
- a textual include, `inc`, `inl`, `tcc` or `tpp` (`.c.inc`, `.cc.inc`): TD-Review's addition beyond
  SwiftPM's table, which calls them unhandled, because a C-family source compiles them through
  `#include`.

Anything else there is `other`. The components below the source or `Plugins` directory are read in one
pass from the top: a component starting with `.`, or one with an ignored extension (`docc`, `xcodeproj`,
`playground`, `xcworkspace`), makes the path `other`; a directory with a resource extension makes it
production and ends the walk, so a hidden file inside an opaque resource is part of it. The target
directory (the first component, when the path has more below it) gets the dot and ignored checks but is
never opaque, as SwiftPM never treats a target root as opaque. Then the `.lproj` parent, then the
extension sets. Extensions compare case-sensitively, as SwiftPM's do (`X.SWIFT` is not built).
Tools-version gates are not applied: an older package's `.xib`, `.lproj` file or opaque directory reads
as a current one's would. On Linux (SW-26) SwiftBuild ignores `xcprivacy`, so that profile needs the
triple-dependent rule. A test pins the table, so a SwiftPM change to it is a deliberate edit.
- *What follows.* Such a path is listed in the IN-6 warning (D18) and has no hunk, because CL-7 diffs
  production paths only. It still keys the production partition (IN-2, `TreePartition`) and still counts
  as a possible production change (E47). A fallback PR whose only change under `Sources/` is such a file
  shows no production hunks and the IN-6 warning, and is still not test-only, so C2, C3 and X2 do not
  read it as one. C4 is disabled under a head fallback (no module reach). Under a base fallback with a
  static head, a deleted non-built file no longer adds its convention module to C4's touched set, which
  SwiftPM agrees with: it was not part of the module.
- *What does not change.* CF-1's declared support targets keep every file `test-support` (E59), and a
  declared snapshot glob still applies to an `other` path. `Tests/<Target>/` keeps D10, as D19 already
  makes a test target's excluded paths its resources. An excluded *Swift* file under the fallback stays
  production: the fallback cannot read the exclusion, and only non-built extensions are answered by the
  file rules. A resource a non-static `resources:` declares, or a file a plugin reads, now reads `other`;
  that is the honest answer when the declaration cannot be read, and the fallback's header line already
  says path:/exclude: are not honoured. The manifest layout is unchanged: a file under a regular target's
  root is production unless an `exclude:` covers it (D19), because `resources:` and `plugins:` can put any
  file in the build (c4-wide-blast-radius's declared `rates.txt` keeps its hunk). The skips that hold
  whatever is declared (dot components, `xcodeproj`, `playground`, `xcworkspace`, `docc`) are not applied
  under a static manifest; that is left for a later decision. When C5 is built (M3), its list of changed
  non-code inputs must read changed `other` and manifest paths, not only production hunks.
- *The warning in `td-review pr` (amends D24).* D24's shortened IN-6 warning applied only to `td-review classify`.
  A fallback PR touching a `.docc` catalog now lists every changed file there, so `td-review pr`'s text and
  its Markdown comment also name the first three paths and count the rest
  (`ClassificationDisclosures.shownWarning`): `… (N more, listed as other in --format json's
  changed_paths)`, since `pr` prints no changed-path list. The JSON keeps the whole warning, as D24 does.
  In the comment the warning stays inside the fenced warnings block (NFR-14). No golden carries an `other`
  path, so none moves, and the schema is unchanged.

**E100. A head whose own build failed is stated first, and its rows name the failed build (EX-4, EX-13,
§6.7, FI-1, FI-10, RP-2, TQ-6, E48, RP-5; amends E37, E41, E52 and E53).** swift-custom-dump #166's head
`Package.swift` declares tools version 6.1 and calls `.treatAllWarnings(as: .error)` (line 56) inside
`#if compiler(>=6.4)`. That API needs PackageDescription 6.2 (`@available(_PackageDescription 6.2)` in
the 6.4 toolchain's manifest API), so under the 6.4 compiler the manifest does not compile, while an
older compiler skips the line. R11 was `build-failed` ("Package.swift does not build") and its 110 cells
read DNC(target), but nothing above the provenance said so: `run_findings` was empty, the headline read
"0 of 110 tests change outcome between old and new code." and "110 indeterminate", the lead read "no
discriminating or flipped tests", and the one NZ-1 group was keyed on R01's HARNESS-INCOMPATIBLE text,
because E37 ranks H1 before the `gate` finding that named R11. §7.7 has no rule for this (B1 is EX-13's
broken base, defined on R00, and the table is closed data, FI-5, NZ-4), so the head's failure is a
headline statement, not a finding.
- *The line.* `HeadBuildFailure` (TDReviewCore) holds R11's status detail, its deciding diagnostic and the
  build-failed arms on head code (R10 too when it was blocked, sharing R11's workspace). It exists only
  when R11 is `build-failed`: a hybrid whose own whole build fails stays HARNESS-INCOMPATIBLE (EX-3) and
  H1 names it in each row, and R00 is B1's. The headline prints it after B1 and before everything else,
  worded from the status, then the diagnostic indented on a line of its own when there is one:
  `Head build failed (R11 build-failed): Package.swift does not build; no change of outcome is counted`
  and `  Package.swift:56:8: 'treatAllWarnings(as:_:)' is unavailable`; with R10 blocked the arms read
  `(R10, R11 build-failed)`. The line does not say the PR broke the build: `build-failed` also records a
  failure that depends on the toolchain (as here), a first build the watchdog stopped ("the build showed
  no progress for N s and was stopped", no diagnostic, so the line stands alone) and a failed dependency
  resolution (unlocated errors, after which every test target is given up and the arm reads "the
  workspace did not build after repair"). It reports the status detail, nothing more. The comment
  prints a bold label built from arm names only, then the detail and the diagnostic as code, never as
  prose (NFR-14), on the findings path and on the path without findings alike. The provenance's arm line
  and diagnostics are unchanged, and the log stays on the arm (E93). The findings path reads the failure
  from `FindingsReport.headBroken`, beside `changed`; `MatrixHeadline.headBroken` serves the report
  without findings.
- *The deciding diagnostic.* The profile marks it: where repair records the first located error outside
  the repair scope as the failure ("<path> does not build"), `BuildDiagnostics` puts that error first, so
  TDReviewCore takes entry 0 and stays language-neutral. Before, an excludable test-file error the log
  printed first stood under a detail naming a production file, and with more than ten errors before it
  the deciding one was cut.
- *No k (amends E41; departs from FI-10 and RP-2 item 2).* Every FI-10 pair's new-code cell is R10 or R11,
  and with R11 build-failed both are gated (R10 is blocked, HARNESS-INCOMPATIBLE or outside the tier), so
  no row counts in k: `RowJudge.countsInK` requires no failed head build, as it requires no B1, which also
  holds if a later profile ran R10 beside a failed R11. `changed` is absent and the k line is left out
  rather than reading a vacuous "0 of n"; the head line says why. EX-5's repeat requests are suppressed
  too, as under B1: no new-code cell can be compared.
- *The lead (amends E52).* TQ-6's lead names the condition:
  `lead: head build failed, no change of outcome counted: hunk view first` (in the comment
  `Lead: head build failed, …`). B1's reason wins when both apply. The view is the hunk view, since
  nothing discriminates and k is not counted.
- *Which cause names the row (amends E37; departs from FI-1).* Among B1, H1 and the gate at one level, a
  `gate` finding with an evidence cell of an arm in `HeadBuildFailure.arms` now comes after B1 and before
  H1, so the row names the failed build rather than a harness limit beside it. The set is that failure's
  arms only, never every `build-failed` arm: R10 `build-failed` beside an R11 that ran keeps E37's order.
  `gate` is not a §7.7 rule, so this departs from FI-1's lowest rule ID in favour of §6.7's reason naming
  the cell. No reason text changes: the gate reason still lists every blocking cell in arm order (§6.7,
  E37), and every finding is still recorded. NZ-1 groups on the primary's key (E48: a reason key, which
  outranks a Support-affected row's support-file key), so #166's rows group by the failed build: the rerun
  shows `×107 R11 DNC(target)`, `×2 R00 XFAIL · R11 DNC(target)` (the reason names each blocking cell)
  and one row whose R00 is NOT-RUN. At tier 2 without drift, an Unchanged or New row reads `R11 DNC(target)`, a
  Support-affected row `R10 DNC(target) · R11 DNC(target)` and a Dropped row `R10 DNC(target)`; at tier 0 a
  Support-affected row reads `R01 not run (tier 0) · R10 not run (tier 0) · R11 DNC(target)` and a New row
  `R01 not run (tier 0) · R11 DNC(target)`; at tier 1 a Support-affected row reads
  `R10 not run (tier 1) · R11 DNC(target)`. Without such an arm the order is E37's, so the rule
  enumeration and the planted fixtures (none has a head that does not build) are unchanged; the generated
  Evaluation text in `docs/rules.md` gains one clause.
- *Deleted test targets.* `FindingsReport.removedTargetRows` counted every dropped or silenced row whose
  R10 cell is HARNESS-INCOMPATIBLE, so a package-level drift (every hybrid cell HARNESS-INCOMPATIBLE, as in
  #166) printed "deleted test targets: their N dropped test(s) …" though no target was deleted. It now
  counts such a row only when its test target is gone at head: the head's layout declares no test module
  of that name (`FindingsContext.headTestModules`, the profile's head test targets as plain names) and no
  row of the module has a head key. A target the head still declares with every test of it removed (a
  helper file left behind) is not deleted, so its dropped rows are not counted. A profile that does not
  supply the head's test modules falls back to the head's rows alone.
- *RP-5 (amends E53).* Schema 1.4 adds `headline.head_broken` (optional, the status detail) and
  `lead.head_broken` (a boolean). `headline.changed` is now absent under B1 or a failed head build: two
  causes where 1.0–1.3 described one, a change of meaning that E53's list of breaking changes does not
  cover. The schema's description says so, and a consumer reads `base_broken` and `head_broken` rather
  than inferring either from the absence. A lead stored before 1.4 decodes with `head_broken` false.
- *What does not change.* The exit status stays 0 (RP-8). R11 INFRA (exit 3, a partial run) and R00 INFRA
  kept their k until E153. A head whose test targets are all given up while its production builds (R11 ran,
  every target DNC(target)) does not trigger the line, unlike B1, which fires on any base repair. classify
  has no arms, so it has no such line.
- *Departures and questions for the PRD.* RP-2 has no headline item for a head that does not build; the
  line sits after item 1. FI-10 and RP-2 item 2's k line is left out when the head build failed: should
  the PRD say so, as EX-13 does for B1? TQ-6's lead gains a second stated condition beside E52's B1.
  FI-1: should it say which cause names an Indeterminate row when several block it? Should §7.7 gain a
  run-level "broken head" rule beside B1? It would need a level and an SM-1 bar, so it is left to the
  PRD.

## EX-9 reruns after the M0 measurements (#21, #22)

The two crash-rerun defects #19 found (`docs/m0-measurements.md`, "#19: crash-rerun cost on a real
package"): pending tests rerun in key order up to a limit, and CR1 judged from the reruns that happened.

### Decisions

**E101. EX-9 reruns the tests that were running alone, halves a crashed group of more than 8, runs the
rest together, within 100 rerun processes per run; CR1 needs every running test examined (EX-9, SW-19,
SW-20, CR1, NFR-1, RP-5; amends E17, E47, E75; amended by E111: after a stop, the tests of a test process that
started later are not running, and a module no process listed waits in the pool; amended by E120: a stopped run's
suspects past the budget are halved; amended by E121: overtime after a hang, and a blind run's suspects are
halved past the budget; amended by E124: tests that another swift-testing leaves without results are no suspects).**
- *The problem.* In #19 a Swift Testing trap at the start of a parallel run left 151–245 tests pending.
  E17 reran the first 100 by `TestKey` order, and a free function's key sorts after every suite test's
  (`.` < `/`), so a free trap was never reached: its cell read UNATTRIBUTED, the row was Indeterminate
  instead of N4, and 70–144 innocent rows read UNATTRIBUTED (51–64 even when the trap sorted first).
  Every trap used the whole budget, 137–179 s per run. CR1 fired with "101 tests rerun alone, none
  crashed", wrong twice: `unreproducedCrash(crashedProcess:isolated:)` asked only whether some rerun
  cell was CRASH, ignoring the overflow, and the 101 counted the partner's selection run, whose alone
  rerun did crash. The correction to #21: `ChannelPhase.absorb` ORs the flag only across the EX-2
  batches of one `run(selection:preassigned:)` call; `runPartnerSelection` dropped the selection run's
  flag and added only its rerun count to `isolatedReruns`.
- *How many tests are in flight.* A width probe (`Probes/WidthProbe`: one target, 150 async tests
  sleeping, a sync suite and a free trap 100 ms in, Swift 6.4, 8 cores) counted the function records started and not ended when
  the process died: 144–150 async and 6–7 sync tests, and the trap in flight 3 of 3 times. So the tests
  that had started name the culprit, but in an async target there can be more of them than the old
  limit, and key order again decides.
- *Terms.* A **suspect** is a pending test that was running when its process died or was stopped
  (`.startedWhenProcessDied`, which the outcome mapper sets for a watchdog stop too); in a run with no
  reading (no channel file, or an unreadable one) every test it should have run is a suspect. A suspect
  is fresh until it has run alone, and each test runs alone at most once per attribution. The **pool**
  holds pending tests that are not suspects: they had not started, so they cannot have caused the
  crash; a suspect that finished alone returns to it, because E17 takes its outcome from a together
  run. A **crashed run** has a reading, was not stopped by the watchdog, and has an incomplete process
  segment (today's expression without the blind fallback); a watchdog stop is a stopped run, and a
  blind run is neither. The **budget** is at most `ArmSettings.rerunProcessLimit` rerun processes
  (default 100, used as `max(2, limit)`) per `SwiftArmRunner.run(selection:preassigned:)` call for
  Swift Testing, counting alone, half and together processes and shared across that call's EX-2
  batches: the full run gets 100, a hybrid's selection run 100, and the partner's selection run 100.
- *The algorithm* (`CrashAttribution.attribute`, pure; state in `AttributionState`, groups in
  `AttributionGroup`, runs as `TogetherRun`). The first run's suspects, sorted, form one group,
  halvable when that run crashed. While a group is queued (FIFO): it is halved when it is halvable,
  has more than one test, has more than `ArmSettings.rerunSplitAbove` (8) or more than the budget
  can run alone, and the budget holds both halves' chunks plus one process (at least 3 processes when
  each half fits one `--filter`); each half (`(n + 1) / 2` first) runs in the chunks
  `SwiftTestFilter.chunks` cuts, one process each, holding fresh suspects only, never pool tests.
  Otherwise each test runs alone in key order: CRASH or TIMEOUT is final, a finished test goes to the
  pool; with one process left a suspect is not run (one process is always kept for a together run).
  With no group queued, the whole pool runs together, in key order, cut into chunks whose filter fits
  one `--filter` (`SwiftTestFilter.chunks`, one process each). When the pool is empty as well, the
  suspects that were never run alone run together in the process kept for it (in key order, chunked,
  while processes are left): a cell is final, a test without one stays not rerun alone (it is not a new
  suspect), and a crash of that run is one more crashed process. Without it the kept process went
  unspent, and a culprit that crashed alone left its untried neighbours UNATTRIBUTED with budget left. In a half or pool run a cell is final; a test running when it died is a new suspect (halvable
  only when that run crashed, or was stopped, E120; a blind run is never halved), or, when it already ran alone,
  set aside (E17's "set aside": never rerun alone again); a test not running in a run that completed
  normally is left without an outcome, as a survivor missing from the together run was; the rest
  return to the pool if the run made progress (a cell, a new suspect, or a test set aside or held)
  and are left without an outcome otherwise. *A crash that fresh suspects may explain holds back the set-aside*
  (#22): when a crashed half or pool run has fresh suspects, the tests running in it that already ran
  alone are held (`AttributionHold`) instead. With no group queued, a hold one of whose fresh suspects
  crashed alone returns its tests to the pool, since that suspect explains the crash; a hold with a
  fresh suspect still in the pool waits for the pool run; a hold with a fresh suspect the budget never
  ran alone returns its tests to the pool, since that suspect is not in the pool run and cannot crash
  it; a hold whose fresh suspects have all run alone or got a cell, none crashing alone, sets its tests
  aside. A stopped run, or a crashed run with no
  fresh suspect, sets aside at once (#18). Without the hold, a second trap that had not started at the
  first crash, and ran close after the first trap's neighbours in the pool run, left those neighbours
  UNATTRIBUTED with budget left (3 to 7 innocents of a 200-test target in a sliding-window model).
  Every process spends budget and a requeue needs progress (a release from a hold needs a fresh
  suspect that crashed alone, at most one per culprit, or one never run alone, which happens only with
  one process left), so the loop ends. What has no outcome is UNATTRIBUTED. Lists are sorted, sets serve membership only, and
  queues are FIFO, so the same readings and process outcomes give the same calls and cells (NFR-1);
  which tests had started depends on timing, as the pending set already did. *A lost start event
  corrects itself:* the culprit then sits in the pool, the pool run crashes with it running, and it
  becomes a fresh suspect that runs alone.
- *CR1.* A crashed process is **explained** when one of its running tests crashed alone, and
  **examined** when every running test ran alone or got a cell from a smaller group; one with no
  running test is examined when every test it left without an outcome got a cell later (the first
  run's pending tests, or a half or pool run's tests that had no cell). A test that finished alone has
  no cell (E17 discards that outcome), so one that then ends UNATTRIBUTED leaves such a process
  unexamined. A half or pool run that crashed with none of its tests running and made no progress
  leaves its tests without an outcome, so it is not examined, nor is an earlier process whose running
  tests were among them without having run alone (a first run whose half crashed so): CR1 never
  claims a running test that was not rerun (#21), and those processes get the warning. An earlier
  process whose running tests all ran alone without crashing is examined even when they end
  UNATTRIBUTED, as CR1's pair is: its record names them. Unexplained, examined processes form the run's record,
  `UnreproducedCrash` (TDReviewCore): the process count, the union of their running tests
  (`suspects`, sorted and unique by key, file and line, #39) and those rerun alone (`rerunAlone`). `ArmResult.unreproducedCrashes`
  holds one record per run: the arm's own and, for a pure arm, its run of a hybrid's selection
  (`rerunFor`, EX-6), merged per run by `UnreproducedCrash.merged`; before, the selection run's flag
  was dropped. `ArmResult.unreproducedCrash` is now computed (any record). CR1 is still one finding per
  arm (E47), with one phrase per record joined by `; ` and the union of the records' suspects as
  members (before: the arm's UNATTRIBUTED rows). The phrase is `<label>: <crashed> with no test
  running` when no test was running, `<label>: <crashed>; <n> tests running in <it> were rerun alone,
  none crashed` when all n ran alone, else `<label>: <crashed>; <n> tests running in <it> were rerun
  alone or in smaller groups (<k> alone), none crashed alone`; the label is `R11` or `R11 (rerunning
  R01's selection)`, `<crashed>` is `a test process crashed` or `<p> test processes crashed`, and
  `<it>` is `it` or `them`. `isolatedReruns` keeps its meaning (alone runs, own plus selection), so the
  provenance's "N rerun alone (EX-9)" is unchanged.
- *Blind runs never give CR1.* A run with no reading used to count as crashed whenever it failed
  (`!termination.succeeded`), so a failing run with no stream was a crash. Its tests are now all
  suspects, run alone in key order (never halved), with the warning `no Swift Testing results: every
  Swift Testing test is left for EX-9's reruns, and CR1 is not evaluated for that run`.
- *A crash with nothing pending now gives CR1.* The old `guard !pending.isEmpty` returned before CR1
  was evaluated, so a process that crashed after every test had ended was never judged. Attribution
  now runs when tests are pending or the run crashed; a crash with no test running is an unexplained
  process, examined once the tests it left have cells.
- *Warnings* (on the arm, so the report prefixes `R11: `, or `R11: selection run: ` for a partner's
  selection run), labelled W1 to W3 in the code's comments and test names: W1, suspects never run
  alone, `<n> tests that were running when a test process died or was stopped were not rerun alone
  (limit <L> rerun processes): UNATTRIBUTED` (W1b, a blind run's, `<n> tests of a run that wrote no
  results were not rerun alone (limit <L> rerun processes): UNATTRIBUTED`); W2, tests left without an
  outcome, `<n> tests still had no outcome after EX-9's reruns: UNATTRIBUTED`; W3, unexplained
  processes that were not examined, `CR1 is not evaluated for <p> crashed test processes: some tests
  they left without an outcome got none from EX-9's reruns (limit <L> rerun processes)`. The two old overflow warnings are gone from the Swift Testing path; XCTest's
  stays. Every template passes the deny list (FI-9).
- *The budget is per `run` call.* `SwiftArmRunner.rerunProcessesLeft` is set at the top of
  `run(selection:preassigned:)` and spent by each Swift Testing batch; before, every EX-2 batch got the
  full limit. `<L>` in the warnings is the configured limit (`max(2, rerunProcessLimit)`); when a later
  batch began with less, the parenthesis reads `limit <L> rerun processes, <m> left for this batch`
  (`RerunBudget`), and the left-without-an-outcome warning gains the same parenthesis, since its tests
  may never have been rerun.
- *Chunked together runs.* A together run had at most 100 filters; the pool can hold thousands, so
  each chunk's patterns are joined into one `--filter` of at most `SwiftTestFilter.batchLimit` bytes
  (the arms' M0 finding: a 1.2 MB argument list fails before `swift` runs), and results are matched through an index built once per run
  (`SwiftTestRun.matcher`, the same fallbacks as `match(_:in:)`), not `first(where:)` per test.
- *Types.* New: `UnreproducedCrash` (TDReviewCore/Matrix), `TogetherRun`, `AttributionGroup`,
  `AttributionHold`, `CrashedProcess`, `RerunBudget`, `AttributionState` (TDReviewSwiftProfile/Arms). `PendingTest` gains `running`, `id`, `asRunning()` and
  `precedes`; `ChannelPhase` gains `rerunProcesses` and holds an optional record instead of a flag;
  `ArmSettings.isolatedRerunLimit` is renamed `rerunProcessLimit` and `rerunSplitAbove` (8) is added.
  `isolate`, `isolateSwiftTesting` and `unreproducedCrash(crashedProcess:isolated:)` are removed.
- *Implementation notes.* `attribute` takes `(_ start: AttributionState, split:alone:together:)`; the
  pending tests, first run, limit, threshold and budget left go to `AttributionState.init`, because
  SwiftLint's `function_parameter_count` allows five and the closures must stay non-escaping
  parameters (they capture the runner's `inout self`, so they cannot be stored in a value).
  `rerunProcessesLeft` is an internal `var`, since the Phases extension that spends it is in another
  file. `TogetherRun.init(_: SwiftTestRun)` lives in `TogetherRun.swift` (one type per file).
  `UnreproducedCrash.init` takes `rerunFor` last, with its default
  (`function_default_parameter_at_end`). `ArmResult.init` merges the records it is given
  (`UnreproducedCrash.merged`), so a caller passing one record per batch still stores one per run.
- *RP-5.* `unreproduced_crash` keeps its shape (a required boolean) and gains a description stating its
  new meaning: a crashed test process of the arm's own run, or of its run of a hybrid's selection,
  whose running tests were all rerun alone or given an outcome in a smaller group, none crashing alone.
  `schema_version` stays 1.4: the shape is unchanged and the change of meaning is stated, as E100 did.
  The ledger goldens are unchanged (every arm there is `false`).
- *Expected cost.* About 9 processes for #19's sync trap (8 alone, 1 together) and 16 for a 160-test
  async crowd (10 halves, 5 alone, 1 together), against 101 before. Re-measured on #19's repositories:
  3–9 processes for the full run, R11's reruns 6.7–16.2 s against 137–179 s per run
  (`docs/m0-measurements.md`, "After E101").
- *What does not change.* XCTest (`--parallel` already runs one process per test; only the tests the
  watchdog stopped go pending, and they mostly hang again), apart from the renamed setting. TIMEOUT
  comes only from alone runs. E17 still discards a finished alone outcome in favour of the together
  run's. The tests: `CrashAttributionTests` and `CrashAttributionPropertyTests` drive a simulator
  (traps, pairs, hangs, #18's shrink; async, sync or sliding-window running sets) through #19's sync
  trap (199 suite tests and the free trap, 200 pending), an async crowd, CR1's pair, a pair split by
  halving, #21's exhausted budget, a watchdog stop, the shrink, a blind run, the bound for limits 2,
  3, 9 and 100, NFR-1's input order and chunking; `CrashAttributionHoldTests` through a second trap
  that had not started at the first crash (1 to 5 and 12 positions after it), a held test set aside
  when a pair splits, a half that crashes with none running, a crash with none running whose tests ran
  alone and then had no cell, an earlier process recorded beside it, a held test whose other suspect
  was never run alone, and a later batch's spent budget; `CrashAttributionBudgetTests` through the kept
  process running suspects never run alone (passing, and crashing together) and halving that counts
  chunks; `CrashRerunEndToEndTests` (`TD_REVIEW_E2E=1`) runs a sync crowd with a limit of 16 rerun
  processes and an async crowd with a limit of 20 through the pipeline, where the free trap must read CRASH with N4, its neighbours PASS, no
  CR1 and no UNATTRIBUTED warning.

### Departures and questions for the PRD

- Tests that had not started run together, never alone, and halving narrows suspects with group
  reruns: both depart from EX-9's "one per process".
- CR1's "no isolated rerun reproduces" is read as "every running test rerun alone or given an outcome
  in a smaller group"; otherwise CR1 is not evaluated, with a warning.
- CR1 fires for a crash with no test running once the tests it left have outcomes (otherwise it is
  not evaluated); a blind run never gives CR1.
- A selection run's crash counts toward the pure arm's CR1.
- The 100-process budget is the profile's; the PRD names none.
- A watchdog stop with more suspects than the budget runs alone is halved (E120, #38); before, all but 99
  of them read UNATTRIBUTED wherever the culprit sorted.
- A flaky trap can use up the budget on halving: halving assumes a trap recurs whenever it runs.
- The started-set size in real async packages is unmeasured (`Probes/WidthProbe` is synthetic).
- #18's question (a property shrink under the watchdog) stays open: a shrink that finishes alone and
  stops every group is set aside and reads UNATTRIBUTED.

## The fingerprint's locale (#23)

The defect #15 (4) found (`docs/m0-measurements.md`): the fingerprint said "AppleLocale not set" while
every test process saw en_US.

### Decisions

**E102. The fingerprint's locale is Locale.current as a probe process reads it in the test environment,
once per run (EX-10, §12.6, NFR-1, IN-2, FI-9; amends E15) (amended by E105: its value ends `; LC_ALL=C`).**
- *The old reading.* E15's `defaults read -g AppleLocale` ran with a probe home nothing created, so
  `defaults` exited 1 and every header said "AppleLocale not set" while every test saw en_US (#23,
  `docs/m0-measurements.md` #15 (4)). It ran once per pure arm and once per hybrid, not once per run as
  its comment said. Even with the home created it reads the account's global variable, not
  `Locale.current`.
- *Evidence* (`Probes/EnvProbe`, captures at commit 227c27c). 13 of 13 test processes without a locale
  argument read the account's en_US, under `LC_ALL=en_US_POSIX` and under a redirected home whose global
  preferences set en_US_POSIX. Only the argument domain changed it (3 of 3 route processes), and TD-Review
  passes none.
- *The probe.* `td-review pr` starts its own executable as `td-review locale-probe <file>` (hidden from
  `--help`) once per run, before the first arm: under `SwiftDeterminismControls.testEnvironment` plus
  `.td-review.yml`'s pinned variables, with a home and temporary directory it creates under the run's
  scratch directory, and under `SupervisedProcess` with a 10 s inactivity limit (a hang costs at most
  about 40 s with the 30 s grace period). A self-exec costs about 10 ms. When TD-Review cannot find its own
  executable (`Bundle.main.executablePath`, else `arguments[0]` made absolute when it names a path) the
  probe is not run and the run warns.
- *What it writes.* `Locale.current.identifier`, 1234.5 from a default decimal `NumberFormatter`, and
  any AppleLanguages / AppleLocale that XCTest's (`com.apple.dt.xctest.tool`) or Swift Testing's
  (`swiftpm-testing-helper`) own preference domain sets for the current user, for any host or this
  host. Those domains are read explicitly because the probe's process name differs from the runners'
  (the EnvProbe captures' `bundleIdentifier` and `processName`). CFPreferences consults a runner's own
  domain before the global one; that search order is documented, not measured. A value that is not a
  string or an array of strings is written as its type name only, never `String(describing:)`, which
  can print an address (NFR-1).
- *Parent-side handling.* The parent reads at most 64 KiB of the file (a longer one is unreadable),
  decodes it and validates it: the identifier 1–256 scalars, the sample 1–64, else the output is
  unreadable; settings of any other domain or key are dropped, two settings with the same domain, key
  and host make the output unreadable (the probe writes each at most once, so at most 8 are kept),
  each value is cut to 256 scalars (with `…`), and everything is escaped (every scalar outside
  printable ASCII, and `"` and `\`, as `\u{XXXX}`) and sorted by domain, key, host and value. No path, PID or time enters a reading. A valid file
  with exit 0 is a reading even when the watchdog fired. The fingerprint's `locale` reads, verbatim:
  - read: `Locale.current=<id>; 1234.5 formats as "<sample>"`, then per setting
    `; <channel>'s runner (<domain>) sets <key>=<value>` (with ` (this host)` for a host-specific
    value), then `; LC_ALL=C` (`; LC_ALL=en_US_POSIX` until E105; the same below);
  - no probe command (in-process callers): `Locale.current not read (no probe command); LC_ALL=C`;
  - a failure: `Locale.current not read (<reason>); LC_ALL=C`, where the reason is one of
    "the probe could not be started", "the probe showed no progress for 10 s and was stopped", "the
    probe exited with status N", "the probe was stopped by signal N", "the probe's output could not be
    read" and "TD-Review's own executable could not be found". The report's warnings then add "the locale
    probe failed (<reason>), so the fingerprint's locale gives only LC_ALL, which Foundation's
    Locale.current does not follow on macOS (EX-10, E102)". A failure is never replaced by an
    in-process read, which would change the provenance silently.
- *Why not in TD-Review's own process.* Pinned variables would not reach the reader, and off macOS
  Foundation follows LANG / LC_ALL, so TD-Review's own environment would give the wrong answer.
- *Why not a probe package through `swift test`.* A package build per run (seconds to tens of seconds
  while NFR-15 is open), a build failure mode and a cache TD-Review does not keep. Its gains over this probe
  are SwiftPM's DYLD variables, which do not affect `Locale.current`, and the runner's process name,
  which the explicit domain read covers.
- *A run-level fact.* Like the toolchain line, every arm of a run shares the one reading, so EX-10
  cannot see a locale change within a run and a probe failure never makes an arm INFRA. A failure does
  change that run's arm keys (IN-2): runs differ, not arms. AppleLocale is no longer recorded on its
  own. The header's "time zone and locale" control now says Foundation's `Locale.current` does not
  follow LC_ALL on macOS (FI-9: the new strings pass `DenyList`).
- *Limits.* User formatting overrides that do not change the identifier (24-hour time, date formats)
  are not captured, and no date sample is taken (time zone has its own field, and a date sample would
  churn every key on each OS / ICU update). Argument-domain values a runner might get are not seen. The
  runner domain names are SwiftPM 6.4's. On Linux the probe is TD-Review's Foundation, not the tested
  toolchain's, and it may fail to start when TD-Review needs `LD_LIBRARY_PATH`, which the test environment
  does not pass; that shows as a warning, never as a wrong value. In-process callers read "not read (no
  probe command)".
- *§12.6's [U]* ("may not follow LC_ALL") is answered by #15 (4): it does not.
- *Tests.* `LocaleProbeTests` (the sample under de_DE and en_US, the escape rule, a fake probe's
  reading with a keyword-carrying identifier and a narrow no-break space, the foreign domain and unknown
  key dropped, a setting written twice in either order or 10,000 times, a file over 64 KiB, the
  environment the probe gets with its home and temporary directory, every failure reason, the timeout
  and a file written before it, no command spawning nothing, the exact strings and FI-9 for every
  failure reason's value and warning, and the probe's own file twice byte-equal);
  `SkippedHybridDisclosureTests` (a skipped hybrid's
  fingerprint gives the run's reading and spawns nothing); `LocaleProbeCLITests` (the hidden
  subcommand writes its file, prints nothing, and is not in `--help`); `LocaleFingerprintEndToEndTests`
  (`TD_REVIEW_E2E=1`: on both channels and both arms of a tier-0 run, the test process's `Locale.current`
  and 1234.5 sample are the fingerprint's, and both arms' values are equal). A Swift Testing
  `Issue.record` comment is the issue's `details` in the report (its `message` reads "Issue recorded"),
  an `XCTFail` text its `message`, so the end-to-end test reads both.
- *The signal case sent SIGKILL, not SIGTERM (until E103).* `CleanupRegistry.installSignalHandlers` sets SIGINT and
  SIGTERM to `SIG_IGN`, and `SupervisedProcess.spawn` sets only `POSIX_SPAWN_SETSID` (no
  `POSIX_SPAWN_SETSIGDEF`), so an ignored disposition carries over through `posix_spawn` and `exec`.
  Once any `SwiftMatrixPipeline.run` in the process has installed the handlers (other suites in the
  same `swift test` process do), every supervised child starts with SIGINT and SIGTERM ignored: the
  probe, whose `kill -TERM $$` then exits 0 and reads "the probe's output could not be read", and every
  test process under `td-review pr`, which a direct `swift test` does not do (EX-11, E15). The cause is not
  `sh`: a `posix_spawn`ed `sh -c 'kill -TERM $$'` ends by signal 15 under a default parent and exits 0
  under one that ignores SIGTERM. This predates E102 and was an open defect, not changed here (the
  measurements' defects table). Fixed by E103, which also resets the signal mask; the signal case sends
  SIGTERM again.

### Departures and questions for the PRD

- §12.6 (the controls table) and EX-10: the fingerprint records the `Locale.current` of a probe process
  in the test environment, plus the runner domains' locale keys, not of the runner process itself.
  §12.6 asks that "the fingerprint records the effective locale, not only the variable". The
  measurements' open defect (#15 (4), and #23) asked for "a small probe launched exactly as the test
  runner is", which taken literally would need a probe package through `swift test`, a build per run.
  Does this probe's reading meet §12.6's "effective locale"?
- §12.6's **[U]** "may not follow LC_ALL" is measured (#15 (4)): it does not. Can it become **[V]**?
- The `LC_ALL=en_US_POSIX` pin does nothing on macOS (EX-11): there is no `en_US_POSIX` C locale under
  `/usr/share/locale`, and every capture under TD-Review's environment has a null C-library locale. Keep it,
  change it to `en_US.UTF-8` or `C`, or disclose it? Recorded, not changed here (answered by E105: `C`).
- The AppleLocale pin question (#15 (4)) is unchanged.

## Supervised children's signals and EX-2 batch candidates (#24, #25)

Two defects in the arms' process handling: #24, found by E102's tests (`docs/m0-measurements.md`,
"Defects and PRD questions found"), and #25, which E101's design found and left out of its scope.

### Decisions

**E103. Every supervised command starts with SIGINT and SIGTERM at their defaults and no blocked signals
(EX-11, E15, NFR-7; amends E16; E132 adds SIGHUP to the two, unless TD-Review was started with it ignored).**
- *The problem.* `CleanupRegistry.installSignalHandlers` sets SIGINT and SIGTERM to `SIG_IGN` (its
  dispatch sources read them), and `SupervisedProcess.spawn` set only `POSIX_SPAWN_SETSID`. An ignored
  disposition survives `posix_spawn` and `exec`, so once a pipeline had installed the handlers every
  child, test processes included, started with both signals ignored: a test or tool that sends itself or
  its children SIGTERM or SIGINT kept running, which a direct `swift test` does not do (#24, E102's note).
- *The fix.* `spawn` resets `CleanupRegistry.handledSignals` (SIGINT, SIGTERM and, since E132, SIGHUP: the one list both use) to
  `SIG_DFL` with `posix_spawnattr_setsigdefault` and `POSIX_SPAWN_SETSIGDEF`, and sets an empty signal mask
  with `posix_spawnattr_setsigmask` and `POSIX_SPAWN_SETSIGMASK`. Only the signals TD-Review itself changes
  are reset: a disposition TD-Review inherited (a `nohup`'s SIGHUP, say) passes through, as it would to a
  direct `swift test` started from the same shell.
- *Why the mask too* (measured on macOS 27.3, a `posix_spawn`ed `perl` reading its own mask): a thread of
  libdispatch's pool or of Swift concurrency's cooperative pool blocks 20 signals (1, 2, 3, 6, 14, 15, 16,
  18–26, 28–31: SIGINT and SIGTERM among them), and a spawned child inherits the spawning thread's mask;
  the main thread and a plain `Thread` block none. `td-review`'s commands run synchronously on the main thread,
  so its own children inherited the mask TD-Review was started with (empty from an ordinary shell); but a
  caller in-process (Swift Testing runs tests on the cooperative pool, so `LocaleProbeTests` and every
  pipeline test) spawned with SIGINT and SIGTERM blocked, and there resetting the disposition alone is not
  enough: `sh -c 'kill -TERM $$'` still exits normally, the signal left pending.
- *The mask is emptied, not passed through.* A shell passes on the mask it inherited (a parent blocking
  SIGUSR1 that execs `sh`, `zsh` or `bash -c` gives their `perl` child SIGUSR1 blocked), so when TD-Review
  itself starts with signals blocked, its children now differ from a direct `swift test` started from the
  same place. TD-Review cannot tell an inherited mask from one its own pool threads added on another caller's
  thread, and a test process that cannot receive SIGINT or SIGTERM is the defect, so every child starts
  with nothing blocked. Dispositions are different: TD-Review knows which ones it changed, so only those are
  reset.
- *Foundation's `Process`* (git, `ps`, the toolchain query, `clean`) already resets them: its child of a
  parent ignoring both ends by SIGTERM and by SIGINT. Only `SupervisedProcess` spawns with `posix_spawn`.
- *Tests.* `SupervisedProcessTests` installs the handlers, checks that the test process ignores both
  signals, then that `sh -c 'kill -TERM $$'` and `kill -INT $$` end by signal 15 and 2 with nothing after
  the kill printed, and that a child spawned from a thread blocking SIGUSR1 has it unblocked (read by
  `perl`, since a shell may clear its own mask); without the fix the signal checks fail, and without the
  mask both do. `LocaleProbeTests`' signal case is back to SIGTERM (`kill -TERM $$` reads "the probe was
  stopped by signal 15"), after installing the handlers itself.

**E104. Each EX-2 batch's candidates are the tests its own patterns were built for (EX-2, EX-9, E101;
amends E31).**
- *The problem.* `SwiftArmRunner.run(selection:preassigned:)` passed every batch the candidates of the
  whole selection for its framework. A batch that wrote no readable results then made every one of them a
  running suspect (Swift Testing) or reran every one alone (XCTest): tests of other batches, which may
  already have cells, ran again, so one test could have two cells in the arm, E101's shared budget was
  spent on tests the failed batch never ran, and innocent tests joined a blind run's suspects (#25). It
  needs a selection whose filter passes `SwiftTestFilter.batchLimit` (262,144 bytes, a few thousand
  tests), so no M0 package hit it.
- *The fix.* A `TestSelection` is built from `TestSelection.Pattern`s (a pattern and the row's key) and
  keeps the bare keys each pattern was built for. `TestSelection.batches(_:limit:)` cuts a framework's
  patterns with `SwiftTestFilter.groups(_:limit:)`, the grouping `SwiftTestFilter.batches(_:limit:)` now
  joins, so the filters are byte for byte what they were, and gives each `FilterBatch` its filter and its
  keys. `run` filters each batch's candidates by its keys; a whole-tree run (no selection) still takes every
  entry. A key is held as the pattern selects: a prefix pattern holds the bare key (every test with that
  module, suite path and name), a whole runner ID for a row with ID-3's tie-breaker holds the key with
  that file and the declaration's first line (`TestSelection.Pattern.member`,
  `FilterBatch.contains(_:file:line:)`), so two same-named tests in different files, or two overloads in one
  (#48), selected by their runner IDs belong to their own batches even when the cut falls
  between their adjacent patterns. Before #48 the file alone was held, so each of two overloads cut apart was in both
  batches.
- *Ties with one runner ID (#38).* Two tied rows where one has a runner ID and the other only the prefix
  pattern (its partner's reading had no source location): the prefix pattern selects both tests, so
  `TestSelection` leaves the runner ID out. Before, a cut between the two patterns ran and held one test in
  two batches. The tests selected are the same, and both rows keep their keys.
- *Unchanged.* The batch order, the filters, the selection's keys and row keys, and XCTest's rerun limit,
  which stays per batch (E101). `SwiftArmRunner.filterBatchLimit` (default `SwiftTestFilter.batchLimit`)
  exists so tests can split a small selection.
- *Tests.* `FilterBatchTests`: `TestSelection.batches` puts every selected key in exactly one batch of its
  framework with the same filters as before (a tie-broken key under a prefix pattern by its bare key); two
  tied rows' runner-ID patterns cut into two batches each hold only their own file's test, two overloads' only their
  own line's, and a runner whose batches are all blind reruns each once (before: twice, two cells each); `SwiftTestFilter.groups`
  joins to `batches` at several limits; and a runner whose processes all fail (no package directory) with
  one batch per test reruns each selected test once and gives it one cell, gives a preassigned test none
  though its pattern runs, and never touches unselected tests (before the fix: 10 alone runs and two or three
  cells per test, the test's failures).

## The LC_ALL pin (#26)

The PRD question #15 (4) found (`docs/m0-measurements.md`, "Defects and PRD questions found"; E102's
questions for the PRD): §12.6's `LC_ALL=en_US_POSIX` pins nothing on macOS.

### Decisions

**E105. Every test process gets `LC_ALL=C` (EX-11, §12.6, EX-10, NFR-1; amends E15 and E102).**
- *The problem.* `en_US_POSIX` is a Foundation (ICU) locale identifier, not a C-library locale name:
  macOS has no `/usr/share/locale/en_US_POSIX`, so `setlocale(LC_ALL, "")` fails and the C library stays
  in "C" (#15 (4): every capture under TD-Review's environment has a null C-library locale), and Foundation's
  `Locale.current` does not follow `LC_ALL` on macOS at all (E102). So the header's "TZ=UTC,
  LC_ALL=en_US_POSIX" and the fingerprint's `; LC_ALL=en_US_POSIX` named a pin that did not exist (#26).
- *Measured* (macOS 27.3, a C program calling `setlocale(LC_ALL, "")` under `env -i`): under `en_US_POSIX`
  the call fails (returns null), leaving the C library in "C" with `MB_CUR_MAX` 1 and codeset US-ASCII;
  no `LC_ALL` at all and `C` return "C" with the same state; `C.UTF-8` and `en_US.UTF-8` exist and give
  `MB_CUR_MAX` 4 and UTF-8.
- *The choice: `C`.* The locale POSIX guarantees on every system, so it pins the C library on Linux too
  (SW-26, not measured: glibc's locales are named like `en_US.UTF-8`, and it ships no `en_US_POSIX`); and on macOS it is what test
  processes already got, so no test runs differently: only the header, the fingerprint and the arms' keys
  change. `C.UTF-8` would be nearer a developer's shell but would change how today's tests run (multibyte C
  functions) and may be missing on Linux (glibc builds in only `C` and `POSIX`; since 2.35 it ships
  `C.UTF-8`'s source, which must still be installed); keeping `en_US_POSIX` with a disclosure keeps a value no C
  library accepts; dropping `LC_ALL` behaves like `C` today but only while nothing else passes `LANG`
  or `LC_*` through. TD-Review's own git commands already run under `LC_ALL=C` (`GitProcess`).
- *What changes.* `SwiftDeterminismControls.pinned["LC_ALL"]` and the control's setting read `C`: the
  header's controls line says `TZ=UTC, LC_ALL=C`, the fingerprint's `locale` ends `; LC_ALL=C`, and its
  `pinned` field (built from the same table, shown only in the JSON's arms, and part of every arm key)
  reads `LC_ALL=C SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC`. Two arms of one run always share them, so no
  comparison inside a run changes (EX-10); a fingerprint recorded before E105 differs from one after in
  those two values. Foundation's `Locale.current` is unchanged (the
  account's AppleLocale, E102), and the control's "may mask" text already says it does not follow
  `LC_ALL` on macOS.
- *Unchanged.* Appendix A's ledger fixture and goldens (`LedgerFixture`, `docs/conformance/ledger-pr42-m1.*`)
  keep §12.6's `en_US_POSIX`: they are the PRD's document, not TD-Review's controls. The M0 probes'
  scripts (`Probes/EnvProbe/run.sh`, `Probes/CrashProbe/run.sh`, `Probes/CostStudy/coverage/lib.sh`) keep
  the value their committed captures and results were taken under (the EnvProbe and coverage READMEs
  and `docs/m0-measurements.md` say so; CrashProbe's README names no locale); macOS's C library reads both as "C".
- *Tests.* `SwiftArmPartsTests` runs `perl`'s `setlocale(LC_ALL, "")` under `testEnvironment` through
  `SupervisedProcess` and expects the pinned name back (under `en_US_POSIX` it printed "rejected" after
  perl's own "Setting locale failed" warnings); the environment and fingerprint expectations in
  `SwiftArmPartsTests` and `LocaleProbeTests` read `LC_ALL=C`.

### Departures and questions for the PRD

- §12.6's controls table and Appendix A's header pin `LC_ALL=en_US_POSIX`; TD-Review pins `LC_ALL=C`. Should
  the PRD's table say `C` (or name a UTF-8 locale and accept that it changes how tests run and may be
  missing on Linux)?

## Assertion helpers folded into their tests (#13)

The design question the M0 real-repository run raised (`docs/m0-real-repo-run.md`, open item 1 and
"Numerics 352"): a bug fix that corrects the assertions of a suite's own helper methods read S3,
most-suspicious.

### Decisions

**E106. A suite's assertion helper called only by its own tests is part of their bodies for CL-3 (CL-3,
CL-2, D9, NO-3, SW-11, E8; amends D9 and E8).**
- *The problem.* swift-numerics 352 corrects wrong expectations in the generic helpers `testCosh<T>` /
  `testSinh<T>` of `ElementaryFunctionTests`, the assertion bodies `testFloat`, `testDouble` and
  `testFloat80` run. D9 made them support items, so the three rows read Support-affected; with R10 and
  R01 genuinely red (FAIL(outside)) they read S3 "Regression masked by a support change", most-suspicious,
  for a bug fix. Counted as assertion edits they read Modified-assertive and M3 (#13).
- *The rule, per revision* (`AssertionHelperQualifier`, profile-side). A function H with base name `n`
  is a structural candidate when it has a body and sits directly in a test suite type S (an XCTest class,
  or a Swift Testing suite: `@Suite`, or a type with `@Test` members) or in an extension of S anywhere in
  the target (nested types are their own suites; file-scope functions never qualify; static, instance and
  generic helpers may); it is not a test, not a lifecycle method, not named like a method an XCTest class
  inherits from `XCTestCase`, `XCTest` or `NSObject` and calls bare (`wait`, `measure`, `expectation`,
  `fulfillment`, `record`, `value`, …: `AssertionHelperQualifier.inheritedNames`, since a helper may
  overload one by argument type alone), not an XCTest D6 candidate, and carries
  none of `override`, `dynamic`, `@objc`, `@IBAction`, `@_dynamicReplacement`, `@_implements` (others such
  as `@MainActor`, `@available`, `@discardableResult` are fine); its body calls no `propertyCheck` (D16),
  so S4's randomised exclusion keeps its meaning; `n` is declared once in the module (no other support
  declaration, test, overload, `#if` / `#else` twin, type or protocol requirement has that base name); no
  support declaration refers to `n` (another helper, setUp, a stored property or its closure, a default
  argument, suite attributes, file-scope code, a nested type's member, H itself); at least one test refers
  to it, every test that does is a test of S (for an inherited XCTest identity, the declaring method's
  suite), and each refers to it only by a direct call from its body: `n(…)`, `self.n(…)`, `Self.n(…)` or
  `S.n(…)` (`HelperCallVisitor`), whose arguments bind to H's parameters (`CallLabelMatcher`: labelled
  arguments in order, defaults skipped, variadics, a closure literal only to a function-typed parameter,
  the trailing closure by SE-0286's forward scan). A call that cannot bind is of another function, so it
  disqualifies H, as do a member access on another base, an unapplied reference, `#selector`, a key path,
  a type named `n`, a mention outside the body (a trait), a local declaration named `n` in the test, and a
  local function among a calling test's own statements with a name H refers to (in the composite below it
  would capture H's reference to the suite member). A helper called by a folded helper has a non-test referrer, so it stays D9 support:
  no transitive folding (sound: its edit still marks its target).
- *Agreement and the assertion condition.* H, keyed by module, suite path and name, is folded only when it
  is a structural candidate at both revisions and has an assertion `AssertionRecognizer` recognises by
  form (relation not `opaque`) at base or at head (`SwiftTestInventory.snapshots`). Opaque assert*, expect*,
  verify*, check* calls do not qualify a helper alone (they match `expectation(description:)` and
  `checkout()`); once folded, its opaque assertions join the multiset like any. Anything else stays D9
  support at both revisions, exactly as before. So a helper new at head, removed at head, moved to file
  scope or another type, or gaining a non-test caller is not folded (Support-affected, as D9 reads it,
  never Modified-looser from a one-sided fold); a helper gutted to no assertion at head still folds, and
  its callers read Modified-assertive, looser (changed when a return preceded the removed assertions,
  below); a test turned into a helper (or back) is a test at one
  revision, and a test is never a candidate, so nothing agrees and nothing folds.
- *A test that moved (#42).* Agreement is per target and suite, so a test that moved with its text unchanged may
  fold a helper on one side only, or the same helper of another suite. Then neither side's fold counts, and what the
  test reaches decides (D9): the row is Unchanged when those are the texts it reached before, else Support-affected.
  When they differ, a silence marker of a helper that folds at head still makes the row Silenced (D4), and a row
  whose arguments changed too, so that it is Modified-input, still names the helper's file as a cause. When a helper
  of one name folds on both sides and differs, the folds stand and the row is compared as folded.
- *Mechanics.* `td-review inventory` does not fold: ID-1, SW-13 and `docs/conformance/inventory-fixture.json`
  are byte for byte unchanged. Classification reads both revisions at once
  (`SwiftTestInventory.snapshots(base:head:package:)`, from `SwiftClassification.analyze`,
  before `ChangeClassifier`); each target is scanned once (`ModuleScan`, which keeps the syntax), and the
  folded snapshots are the ones `SwiftRevisionAnalysis` stores, so failure sites, DNC assignment and every
  later step see the agreed fold. TDReviewCore gains `InventoryEntry.fold` (`AssertionFold`: the
  `FoldedHelper`s, each with its `Suite.Path.name`, file, span and the hash of its full declaration text
  with its `#if` chain; the fold hash, SHA-256 over the raw body hash and each helper's spelled name and
  declaration text in sorted order, so a changed default argument or constraint is seen; and the composite
  facts). It is never encoded, and `bodyHash` stays the declaration's own, so ID-5's `TestMatcher` and D6's
  `NoLongerDiscoverableMatcher` still pair on raw hashes (a test renamed in the PR that edits its helper
  still pairs by identical body and reads Modified). `ChangeClassifier` reads a row Modified when the raw
  body hash, the fold hash (`foldedBodyHash`) or the arguments differ; `SwiftBodyComparator` compares
  `comparedBody`. The composite (`AssertionHelperFolding`) is the folded helpers' declarations, sorted by
  suite path and name and each once however often it is called, prepended to the caller's statements and
  read by `BodyFactsExtractor`; prepending keeps the caller's early-exit count (a trailing
  `if done { return }` after the call is no new early return) and its lexical scope for `let` and `var` (a
  caller's local named like the helper's tolerance property is not captured; a local function is visible
  in its whole statement list, hence the rule above). A helper's own returns before its last assertion are
  early exits of the caller, read as in a test body of its own: a `return` leaves only the helper, so it
  skips the helper's later assertions and not the caller's. A helper loosened by an early `return` reads
  looser; as in a test body, an assertion added or removed after an existing return in the helper also
  changes the count, so that edit reads `changed` (assertion added or removed, with the early return). The
  helper's declaration adds no condition depth (`AssertionContext.conditionDepth`'s
  `transparent`), so a test that starts calling an agreed helper in place of the same assertion inline does
  not read "assertion now conditional", and a conditional assertion replaced by the call reads stricter. Each helper's locals read `Suite.name::local` in
  the facts, so D12's name pairing never pairs the locals of two helpers. `isEmptyBody` stays the caller's
  (D2); the helper's silence markers join the caller's (D4: a helper gaining `withKnownIssue` or `XCTSkip`
  makes its callers Silenced); a helper under `#if` or `@available` (its own, its type's or its
  extension's), or with `#if` in its body, makes its callers `config-dependent` (D15); every caller carries
  the new `RowFlag.foldedHelper` at both revisions. The folded helper is neither a support item (no D9
  cause) nor a context declaration: its references join each caller's before `TestContextBuilder` applies
  (SW-14), so its callees stay context members and callgraph scope still reaches them. Inherited XCTest
  identities fold like their declaring method. `SupportAnalysis` and `SupportItemReach` are untouched.
- *Failure sites and DNC (amends E8, SW-11's reading).* `FailureSiteLocator` reads a failure inside the
  span of a helper the test folds as `assertion`, matched on the issue's path alone and keyed by the test's
  identity (XCTest's console names no declaring file). Only N1 reads the site, so a new test failing inside
  its folded helper reads N1, not N1i; helpers kept as support still read outside. In
  `SwiftMatrixPipeline.repairCells` a diagnostic inside a folded helper's span is the caller's own:
  DNC(unit), whether the helper is in the test's file or in another excluded file, and its diagnostics join
  the issue's details.
- *Disclosure.* The flag `folded-helper` appears in the classify text's `flags:`, the classify JSON (still
  0.1: an added value of an existing field) and the PR JSON's `facts.flags`, so the PR schema goes to 1.5.
  Each snapshot notes "assertion helpers counted in their calling tests' bodies: N (E106)" when N > 0 (a
  count, so no repository text reaches the header, NFR-14; both revisions give the same N, shown once). A
  Modified row whose folded helper changed adds the reason "assertion helper `Suite.name` changed (E106)"
  per helper, sorted; reasons reach only the classify text and JSON, never the Markdown comment. Both
  templates pass the deny list (FI-9).
- *Tests.* `AssertionHelperQualificationTests` (an XCTest class, an extension in another file, a Swift
  Testing `@Suite`, static (in an XCTest class and a Swift Testing suite), generic, `self.` / `Self.` /
  `S.` calls, a nested suite, an inherited identity qualify; opaque-only helpers, a setUp, helper,
  stored-closure or default-argument referrer, a subclass or other-type caller, `other.n()`, an unapplied
  reference and a local `n` do not); `AssertionHelperExclusionTests` (an overload, a same-named property
  elsewhere, `#if` twins, recursion, no callers, `override` / `@objc` / `dynamic` / `@IBAction`,
  `#selector`, a trait mention, file-scope, nested non-suite and property-check helpers, an XCTest D6
  candidate and a Swift Testing `setUp` do not qualify; `@MainActor`, `@available` and
  `@discardableResult` do not stop one); `AssertionHelperFoldingTests` (agreement: a non-test caller
  gained at head, a move to file scope, a helper new at head, a gutted helper, a test turned into a helper;
  folding: a corrected expectation reads changed with the reason, an added assertion stricter, a widened
  tolerance looser, a helper literal input, a renamed parameter structural, an inlined helper still
  Modified, `withKnownIssue` Silenced, `#if` and `@available` config-dependent, non-callers Unchanged with
  their entries identical to `td-review inventory`'s; the d13-2 early-exit and shadowing regressions, which
  fail when the helpers are appended instead; ID-5's rename); `AssertionHelperFactsTests` (an early return
  added in a helper reads looser, a late one or one in a closure does not; extracting an assertion into an
  agreed helper adds no depth, a conditional assertion replaced by the call reads stricter; a caller's
  local function named like a helper's reference keeps it support, one nested in a closure does not;
  helpers named `wait` or `measure` never qualify, even when they overload the inherited method by type;
  calls through defaults, variadics and trailing closures bind (a trailing closure skipping a defaulted
  closure parameter), a wrong label, an extra argument or a closure for an `Int` parameter does not); `AssertionHelperFoldingDisclosureTests` (`td-review inventory` not folding;
  the note and reason wording; NFR-1 across runs, file order and declaration order); `FoldedHelperSiteTests` (a helper line
  reads assertion for its caller and outside for another test or a support-kept helper; DNC(unit) for a
  diagnostic in a folded helper in the same file or another); `RealRepositoryRegressionTests`' "E106:
  swift-numerics 352's generic helpers" (trimmed base and head: `testFloat`, `testDouble`, `testFloat80`
  read Modified-assertive with `folded-helper`, no helper cause and both helpers named, `testFloat80` also
  config-dependent, the class's other test Unchanged; it fails with the fold disabled);
  `FoldedHelperFindingsTests` (352's cells read M3 folded, and as support S3 before E133 and S5 since; a helper loosened to mask a
  regression reads M4 folded, S3 as support); planted variants `m3-intended-change/suite-helper` (M3 fires,
  S3 does not), `m4-loosened-to-pass/suite-helper` (M4 fires, S3 does not: the level drop as tested
  behaviour) and the control `m4-loosened-to-pass/shared-helper` (the helper also called from another
  suite stays support: S3, not M4).
- *Unchanged.* `td-review inventory` and its fixture, the raw `bodyHash`, ID-5 and D6 pairing, file-scope
  helpers (D9 support as before), helpers called by helpers, `SupportAnalysis` and `SupportItemReach`, the
  rule table and `docs/rules.md`.
- *Departures from the request's design.* The D6 exclusion applies to XCTest D6 candidates only: D6 makes
  every non-test function of a Swift Testing suite a candidate, so applying it there would rule out every
  Swift Testing helper; a helper's D6 entry could only pair with a base test of the same key, which the
  uniqueness rule forbids, so leaving them in is sound. Uniqueness also counts type names and protocol
  requirement names (a helper may witness one). Each `FoldedHelper` carries its own declaration hash, so
  the classifier can name the changed helpers. A Modified or Silenced row whose changed folded helper sits in
  another file names that file first in where-to-look (WL-1; `[helper]`, `helper-file` in the JSON, whose
  schema goes to 1.6), X3's included: the tables print such files (at most three, and in an NZ-1 group every
  member's), then the first other place, then `+n more`. No other column names a helper's file (#38).
- *Helpers that aren't folded (#48).* A Modified or Silenced row names, in the same way, the other file of a helper that
  isn't folded, when the head test calls it and the PR adds or edits it (#48): its text is nowhere in the base's test
  targets, so a helper that only moved is not named, unless it came from a test-support target. "Calls" is D9's lookup
  (`LexicalReach`): by its bare name, from the test or from what the test reaches, at file scope or in the test's own
  suite, a type around it or one these inherit from (`extension XCTestCase`). A wrong first place to look costs more
  than none, so the call must fit that declaration and may be of no other that is seen there, unchanged ones too: its
  arguments bind (`CallLabelMatcher`), and an `async` function's call is awaited. For the others, a parameter whose type
  is a name (`Body`, a generic `T`) may take a closure, since the name may stand for a function type. And no other module
  is known to have one of the name: it is none of XCTest's assertions, and every call of that name at base may be of what
  the name finds in the target from where that call is written (a spy's `expectation` property is not what a test's
  `expectation(description:)` calls).
  So a new overload of `XCTAssertThrowsError`, two that differ in types alone, and a function passed as a value
  (`forEach(check)`) name no file. Any such function counts, with an assertion or without: a predicate
  (`#expect(accepts(total))`) decides a test as much, and can't be told from a builder by its form. Not named: the
  test's own file, which the row shows; constants and the members of fixture types, which a type's name reaches all at
  once and which would fill the three places; a member of a value (`rate().isTen`), whose type isn't known; a helper
  called through a type's name (`Checks.total()`); and a helper in a test-support target. A Support-affected row already
  lists its support files.

### Departures and questions for the PRD

- *CL-2.* A folded helper's edit no longer marks the whole target: tests that do not call it lose
  Support-affected, so S1, S3 and S4 can no longer fire for them.
- *D9.* Non-test code in a test file is test support unless it is a folded assertion helper.
- *CL-3.* A test's "body" includes the folded helpers' declarations; should §6.4 define an assertion helper?
- *NO-3.* "At the assertion" covers the spans of the helpers a test folds.
- *SW-11.* DNC(unit) covers a diagnostic in a folded helper.
- *The level drop.* A helper loosened to mask a regression reads M4 "Loosened to pass" (suspicious), not S3
  (most-suspicious), with the direction recorded and the helper named in the reasons. Should M4 be raised
  when its loosening sits in a folded helper?
- *Call-site context is not lifted.* A `guard … return` before a call is no early exit of the helper's
  assertions, and a call inside an `if` does not make them conditional. A helper folds once however often
  it is called, so a caller that drops two of three calls reads only what the call sites change (a literal
  argument reads input, an opaque `check*` call "assertion removed"), not the helper's assertions removed.
- Should file-scope helpers (common with Swift Testing) qualify? Should opaque-only helpers (`assertClose`)?
- TQ-1's buckets and VA-7's test-change share shift: 352 now counts as a test-changing PR with M3 rows.
- *Residuals.* String selectors and `NSSelectorFromString` (an XCTest class's methods are reachable by
  name at run time), an imported function, or a method a class suite inherits from a superclass outside
  the target other than XCTestCase, with the helper's base name and labels that also bind (an overload by
  type alone; `inheritedNames` covers XCTestCase, XCTest and NSObject), protocol witnesses whose protocol is outside the target, and a renamed file whose only
  non-private anchor in `SupportItemReach` was a folded helper (it loses that anchor). Holding both
  revisions' syntax until agreement roughly doubles the classifier's peak memory for test sources.

## The M0 corpus draw tool (`corpus`)

§13.3's random-sample arm and §16 M0's corpus items ("Not started" in `docs/m0-measurements.md`): N
ordinary merged PRs from public SwiftPM repositories, drawn with a committed seed at pinned SHAs, split by
repository into a tuning split and evaluation draws, with the cheap static screens per PR and buildability by
cause. The tool stops at a run sheet with empty key columns: VA-7's PR-type labels, the answer key and every
other judgement are human work.

### Decisions

**E107. `corpus` draws M0's random-sample arm reproducibly from a committed frame, screens it statically
and records buildability by cause (§13.3, §13.4, §16, VA-7, VA-9, EX-10, SW-9, NFR-1).**
- *The owner's choices.*
  - *The frame keeps test-less repositories*: whether base and head declare a test target is a recorded
    column and a stratum (`no-test-target`), never a filter, because §13.3 draws "without regard to test
    quality" and VA-7's no-test-change bar is read on drawn PRs.
  - *Two-stage capped sampling*: m repositories by seeded hash rank, then up to k PRs from each, because a
    PR-level draw is dominated by a few large repositories. Every PR records the integers its inclusion
    probability needs (`repos_drawn` m, `repos_in_split` M, `prs_drawn_in_repo`, `prs_available_in_repo`),
    so every figure can be reweighted.
  - *The landed pair is primary*: head is the merge commit; base is its first parent for a merge commit or
    a squash, and `merge~c` for a rebase merge of c commits (the c first-parent commits matched in order to
    the PR's own non-merge commits by author email, author time and subject; `git patch-id --stable` only
    for the detail, since a rebase onto a moved base changes the patch ID of a commit whose context moved).
    A fast-forward (no commit created: the merge commit is the PR's head or in its pull ref's history) has
    the branch's own commits as parents, so neither reading applies: its base is the default branch's
    commit before the push (see *The static screen*). The reviewed pair (head `headRefOid`, base its merge-base with the landed base) is
    recorded too when `refs/pull/N/head` was fetched. The landed pair is on the default branch, a plain clone
    has it, and the M0 real-repository run used it (`docs/m0-real-repo-run.md`).
  - *Swift, in this package*: a language-neutral `TDReviewCorpus` library target, a `corpus` executable
    (ArgumentParser) and `TDReviewCorpusTests`. The Swift screen is a public facade in `TDReviewSwiftProfile`
    (`SwiftStaticScreen`); TDReviewCore gains nothing, and no network code enters TDReviewCore or
    `TDReviewSwiftProfile`. It runs under `swift test`, SwiftLint and doc-lint like the rest.
- *The frame.* SwiftPackageIndex/PackageList's `packages.json` at a commit SHA (`--packagelist`, or the
  current `main` resolved and recorded), its bytes' SHA-256 recorded: an enumeration someone else curates and
  versions, so the frame can be rebuilt byte for byte. Each URL is screened with aliased GraphQL queries
  through `gh api graphql`, 25 per batch, sequentially, with at most 5 tries: after 2, 4, 8, 16 s on a transient
  failure (HTTP 502, 503, 504, a reset connection, a timeout, GraphQL's "something went wrong while executing
  your query"), after 60, 120, 240, 480 s on a secondary rate limit. Repository identity is GraphQL's `databaseId` (stable across renames). Exclusions,
  each counted in `frame.json` and none silent: `not-found` (including URLs that are not GitHub
  repositories, never queried), `duplicate` (a later URL, in sorted URL order, resolving to a `databaseId` an
  earlier one has; decided second, so each repository keeps exactly one record), `inaccessible` (a FORBIDDEN
  alias: the repository exists but GitHub will not show it, so it cannot be screened), `archived`, `fork`,
  `mirror`, `no-default-branch`; any other GraphQL error stops the frame. Everything else is eligible, including repositories with no merged PRs:
  they are frame units contributing zero PRs, and a drawn one records 0 available.
- *"Ordinary".* The PRD never defines it. Here: merged (`mergedAt` set; `merge_commit_sha` alone is set on
  unmerged PRs too), base branch the repository's default branch at frame time, author not a bot (GraphQL
  `__typename` `Bot` or a login ending `[bot]`), not a GitHub-generated revert (title beginning `Revert "`),
  with a merge commit, merged inside the window. Each in-window PR that is not ordinary is kept in
  `prs/<database_id>.json` with its reason (`bot`, `revert`, `not-default-branch`, `no-merge-commit`); PRs
  merged outside the window are only counted. Titles and bodies are never committed (privacy, copyright);
  only the derived reason is. A base other than the frame-time default branch that no longer exists (GraphQL
  `baseRef` null: deleted, or a default branch renamed since) reads `retired-base-branch`, counted apart from
  `not-default-branch`, so the bias against PRs merged before a rename is visible.
- *Unreachable repositories.* A drawn repository whose PR file is fetched after the frame and that GitHub no
  longer resolves or refuses access to (a null repository whose every error is NOT_FOUND or FORBIDDEN: a
  deletion, a takedown or an access block, states the frame itself reads as `not-found` and `inaccessible`)
  or resolves to another `databaseId` (deleted and the name reused) is never skipped: its
  `prs/<database_id>.json` records `unavailable` (`not-found` | `inaccessible` when any error is FORBIDDEN |
  `identity-changed`) and no PRs, the draw keeps it in `repos` with `unavailable` and 0 available, and
  `corpus draw` prints it. Skipping it, or stopping on it, would drop a stage-one unit or leave a re-roll as the
  only way out, and either biases every inclusion probability; any other host error stops the draw, since a
  transient or unknown failure is retried rather than recorded.
- *The window.* `[as_of − window_days, as_of]` by the UTC calendar day of `mergedAt`, default 730 days.
  `--as-of` is required: the logic never reads the clock (NFR-1), so a frame is a function of its inputs.
  The window must be closed: `corpus frame` refuses an `--as-of` that is not a past UTC day, and a draw
  refuses to fetch a PR file before the frame's window has closed (the command line passes today's UTC day
  in; `--offline` passes none, since it fetches nothing), because a PR merged later on the `as_of` day would
  change the file.
- *The split.* By repository: tuning when the first 8 bytes of `SHA256("<seed>|split|<databaseId>")`, read as
  a big-endian `UInt64`, fall below the per-mille share of 2^64 (`--tuning-permille`, default 300; an integer,
  so no floating point decides membership). The repositories the M0 real-repository run and the planted
  property fixtures read (`docs/corpus/contamination.json`: those ten plus swift-gen and
  swift-property-based) are forced to tuning with `split_reason` `contamination`, matched case-insensitively
  on GraphQL's `nameWithOwner` or the URL's owner/name, and counted: their PRs were looked at by the tool's
  authors, so they are never evaluation data.
- *The seed.* Default `PackageList@<commit>` (nothing up the sleeve), recorded in the frame; a draw's seed
  defaults to `<frame seed>|<draw name>`. Ranking is by SHA-256 hex (`ContentHash.sha256` of
  `"<seed>|<purpose>|<id>"`), never `shuffled(using:)` or a system generator, because Swift has no seedable
  standard generator whose output is promised across releases.
- *The draw is a pure function* of the frame, the PR files, the parameters and the earlier draws: the
  eligible repositories of the split ranked by `SHA256("<seed>|repo|<databaseId>")`, the first m taken; per
  repository the ordinary PRs not in an earlier draw ranked by `SHA256("<seed>|pr|<databaseId>|<number>")`,
  the first k taken. Evaluation draws are disjoint from tuning by repository (the split) and from every
  earlier draw by PR (the earlier draws, read in ledger order), as §13.3 asks; two evaluation draws may share
  repositories. Adding a candidate never reorders the others. `corpus draw --replay` recomputes a committed
  draw offline, with the identity its ledger entry recorded, and exits 1 when the bytes differ. A draw reads
  `ledger.json` once, before fetching; when its bytes differ at write time (a build opened a draw, or another
  draw was appended, during the fetch) the draw is refused with nothing written, since its selection excluded
  the old ledger's draws; the fetched PR files stay for the retry. A build that opens an evaluation draw
  re-reads `ledger.json` just before writing the opening, so a draw appended while its checks ran is kept.
- *The frame is frozen once a draw exists.* Each draw records `frame_sha256` (SHA-256 of the frame's
  canonical encoding: `frame.json` followed by `frame-repos.jsonl` sorted by URL, as `corpus frame` writes
  them; for a frame the tool wrote this is the files' bytes, while reformatting, unknown keys or reordered lines
  do not change it, since the draw reads only the decoded content) in `draw.json` and its ledger entry; a new
  draw under a frame whose digest differs from any earlier draw's is refused, and `--replay` compares the
  digest first and reports a differing frame with exit 1 even when the recomputed bytes would match, and also
  when the changed frame cannot be recomputed at all (it selects a repository with no committed PR file, or
  another window), naming why.
- *Draw writes.* A draw name is one plain directory name (letters, digits, `.`, `_`, `-`, not starting with
  `.` or `-`), checked before anything is read, so `draws/<name>` never resolves elsewhere. The ledger entry is
  written first, then `draw.json` and `sheet.tsv`; when those fail the draw directory is removed and the
  previous ledger bytes restored, so no draw directory exists without its entry. A leftover `draws/<name>`
  with no ledger entry (an interrupted draw) is refused with its path, never overwritten; `screen`, `fetch`,
  `sheet` and `--replay` refuse a draw the ledger does not name.
- *What counts as a run* (§13.3's "committed before that draw's first run", §13.1's "before any run", §16 M0's
  "before any tool run"). Static screens may run on any draw, opened or not: they are the static diff screen
  §13.3's strata are defined by, and stratifying or reweighting needs them before keys. `corpus build` is a
  tool run: on an evaluation draw it refuses unless `--open` is passed, the checkout is not dirty
  (`revid_dirty` false, so `revid_commit` reproduces the run) and the draw directory has no uncommitted or
  untracked change in this repository's git (its `draw.json` tracked, so a git-ignored directory is refused);
  it records `opened`, with `opened_revid_commit` (the checkout's `HEAD`) and `opened_revid_binary` (the
  binary's SHA-256), in the ledger before the first PR runs.
  An opened draw is never redrawn, and an evaluation draw never rebuilds a built PR; a build may resume the
  PRs not built yet. Once opened, the build's own `build.json`, `build-timing.json` and `sheet.tsv` are not
  counted as uncommitted (a deleted one is), so a resume does not need the partial results committed first.
  An opened draw whose `build.json` is missing, or says `not-run` for a PR that `build-timing.json` records as
  run, is refused before TD-Review runs, so a deleted or rolled-back record cannot make a built PR build again;
  and `--only` naming a PR with no clone or landed pair is refused before anything is written, so a missing
  clone never turns a recorded result back into `not-run`.
- *Comparability.* Every screen and build ignores the corpus repository's own `.td-review.yml`: the screen passes
  empty classification declarations, the build passes `--config docs/corpus/revid.yml` (comments only, no
  keys). Each side records whether the repository had one (`revid_yml_base/head`).
- *Tool identity.* Every frame, draw, screen and build records TD-Review's commit (`git rev-parse HEAD` of the
  repository holding the current directory). The frame, screen and build also record whether its tracked tree
  was dirty (`revid_dirty`); a draw's dirty flag is in its ledger entry, not in `draw.json`. The draw, screen
  and build also record the rule table's fingerprint (SHA-256 prefix 12 of the rule catalogue text, as
  `FindingsEngine` computes it), because §13.3 reads a rule changed after a draw only on the next draw; a
  frame does not depend on the rules and carries none. Screens and builds add `swift --version`'s first line.
  The commit is the checkout's, never read from the `--td-review` binary: `td-review --version` names no commit
  (`0.1.0-dev` on every commit), so the build establishes no more than this: it refuses a binary whose
  `td-review rules` output differs from this checkout's rule document (so `rule_table` describes the binary too),
  and it refuses to resume a draw under a different toolchain line, `td-review --version`, TD-Review binary (its
  SHA-256, `revid_binary_sha256` in `build.json`; an opened draw's ledger entry records it as
  `opened_revid_binary`) or `revid.yml` (its SHA-256, `revid_config_sha256`). `revid_commit` and
  `opened_revid_commit` name the binary's source only when it was built from that clean checkout, which the
  README tells the operator to do just before `corpus build`. `revid_dirty` ignores tracked changes to the
  files the corpus commands write themselves (`frame.json`, `frame-repos.jsonl`, `ledger.json`, `prs/`,
  `draws/`); an edited `revid.yml` (a build input) or `contamination.json` (a frame input) makes it dirty.
- *The static screen* (`SwiftStaticScreen.screen`, `PRScreener`): per PR, `missing-commit` when the
  clone lacks the merge commit and a fetch got the remote's answer that it has none, `not-fetched` when there is
  no clone, or the merge commit or the pull ref is absent without such an answer; the merge method (first, a fast-forward: the merge commit is the PR's
  `headRefOid` or an ancestor of its pull ref, so GitHub recorded the pushed head as the merge commit; the
  landed base is the latest of the branch's first-parent fork point `tip~c` (c GitHub's commit count, which
  counts the branch's merge commits as its first-parent chain does), the merge commit's second parent (a
  "merge main into feature" head, whose main side is the newer base) and `baseRefOid`, among those that are
  proper ancestors of the merge commit, when one descends from all the others: `fast-forward`; else `unknown`
  on the fork point, never `squash`, which would land only the last commit; then two parents: `merge`; one parent and one commit:
  `squash`, since both land the same pair; more commits: the PR's own commits are its c non-merge commits
  since its merge base with the first parent (GitHub's count includes merge commits, which a rebase does not
  replay), `rebase` with base `merge~c` when the c first-parent commits ending at the merge commit match them
  in order by author email, author time and subject, else `squash`, or `unknown` when the merge commit matches
  one of them but the run does not; one own commit is a `squash`; without the pull ref: `unknown`, base the
  first parent); then `SwiftClassification.analyze` on the landed pair with empty
  declarations and the default `target` support scope (CL-2), `ManifestDrift` and its static digest (E91),
  the selected manifest's tools version, `PropertyTestLibrary` and the layout's test modules. It never runs a
  manifest (D19, NFR-8). No `Package.swift` at either side (D23) reads `no-manifest`. `classes` counts rows
  per change class, `randomised_changed_rows` counts rows flagged `randomised-inputs` whose class adds or
  changes the test (new, modified, expectation re-recorded; VA-9 (a) reads changed tests, not every row),
  `property_library_new_targets` names the targets that newly declare a property-test library (VA-9 (d)),
  `fuzz_target_files_head` the Swift files at the landed head that declare `@_cdecl("LLVMFuzzerTestOneInput")`
  (VA-9 (e), `FuzzTargetScan`: `git grep` over the landed head's whole tree as text, reading no attribute, so
  nested packages count, but not a submodule's files; names spelled per D22; per PR, and a repository has a fuzz target when any of its PRs' landed heads does; absent in
  a screen written before the scan),
  `test_declaration_diff` and `inherited_field_diff` read SW-9's declaration diff (§16 M0's declaration
  share), and `strata` lists the §13.3 strata the PR is in, plus `new` (a PR that adds tests: §13.3's list
  leaves it out, but VA-7's test change and VA-9's new and modified rows count it). `no-test-change` is VA-7's: no row is modified,
  expectation-rerecorded, new, dropped or silenced (a support-affected row alone does not count as a change).
- *Fetching.* Full clones only (never partial or blobless, so every object the screen and the build read is
  local), under `<clones>/<database_id>`, outside this repository and any other git work tree (refused inside
  one, checked from the nearest existing ancestor: clones are never committed); each PR's `refs/pull/N/head` into `refs/corpus/pull/N`; any merge commit, parent or head commit
  still missing fetched by name; the gitlinks of the merge commit, its first parent, the landed base the
  screen will read (`MergeMethodInference` run after the pull ref is fetched: `merge~c` for a rebase of c own
  commits, a fast-forward's base) and `merge~(GitHub's commit count)` (the rebase base when the pull ref is
  missing and the branch held no merge commit) initialised
  and their recorded commits fetched into `<root>/<path>`, where `GitRepository.export` reads them (E13),
  nested to depth 3. A submodule path must be relative, without `.` or `..` components, and with no symbolic
  link on the way (checked with lstat), so a planted link cannot point a fetch at another repository; a
  submodule URL must name an allowed scheme (`scheme://`). Git runs with `LC_ALL=C`, no hooks, no fsmonitor,
  no prompts (`GIT_TERMINAL_PROMPT=0`, ssh in batch mode, `SSH_ASKPASS_REQUIRE=never`, empty `core.askPass`
  and `credential.helper`), only https (`GIT_ALLOW_PROTOCOL=https` and `protocol.allow=never` with
  `protocol.https.allow=always`, so a `.gitmodules` URL naming a local path or `ext::` is refused), and the
  `GIT_DIR` family, the askpass and ssh programs, every configuration-injecting variable
  (`GIT_CONFIG_PARAMETERS`, `GIT_CONFIG_COUNT`, `GIT_CONFIG_KEY_<n>`, ...) and the variables that change
  discovery, history, pathspec matching or TLS verification (`GIT_CEILING_DIRECTORIES`, `GIT_SHALLOW_FILE`,
  `GIT_REPLACE_REF_BASE`, `GIT_LITERAL_PATHSPECS`, `GIT_SSL_NO_VERIFY`, `GIT_TEMPLATE_DIR`, ...) removed; replace refs are off
  (`GIT_NO_REPLACE_OBJECTS=1`) and the user's global and system configuration is ignored
  (`GIT_CONFIG_GLOBAL=/dev/null`, `GIT_CONFIG_NOSYSTEM=1`), so a `url.<base>.insteadOf`, `http.proxy` or
  `diff.algorithm` in `~/.gitconfig` changes neither what is fetched nor the patch IDs. A proxy therefore
  comes from the standard `https_proxy` variables, which git's curl reads, and a clone owned by another user
  is refused by git's ownership check (`safe.directory` set globally no longer applies).
- *A failed fetch is not a missing commit* (#30). Seen on tuning-1: a clone ended with `RPC failed; curl 56`, the
  summary counted its 3 PRs among those with missing objects, fetch exited 0, and the screen would have read them
  `missing-commit`, so a dropped connection could have taken PRs out of a sample. `RemoteFailure` reads git's
  standard error: the remote's answers (`not our ref`, `couldn't find remote ref`; for a repository, `could not
  read Username`, which is how GitHub refuses one that is gone or private) are facts about the PR; a failed
  connection, a broken transfer, HTTP 429 and 5xx are tried 4 times in all (2, 4, 8 s apart); those and every
  message it does not know are facts about this run, so an unknown one never reads as a missing commit. The
  report keeps the two apart by name and fetch exits 3 (`ExitStatus.partial`: the rest was fetched) rather than
  2, which says nothing was done. The screen is offline, so fetch leaves its answer in the clone
  (`FetchRecord`, `.git/revid-corpus/answered-<N>`), written once the pull ref and every commit of the PR is present
  or known to be absent, and listing the absent ones: `missing-commit` needs the merge commit on that list. The
  default is `not-fetched`, which also covers an interrupted fetch and a clone an earlier draw made; a clone git
  refuses to read (another user's) reads `error`. A missing pull ref counts because without it a rebase reads `unknown` on the first
  parent: a landed pair decided by a connection. A clone made before the note existed screens as before when it
  has the merge commit and the pull ref (all of tuning-1's 134 PRs do). A submodule commit that got no answer
  also makes fetch exit 3, but the screen reads no submodule, so it changes no status. Git never follows
  submodules by itself here (`fetch.recurseSubmodules=false`): a submodule commit that is gone made the
  superproject's own fetch fail. An existing clone whose branches cannot all be updated for a local reason (a
  deleted `foo` it still has, a new `foo/bar`) still gets each PR's ref and commits by name. A `not-fetched`
  screen names no pair, so it makes no build entry stale.
- *Buildability* (`corpus build`, §16 M0, EX-10): serially, one PR at a time (two arms never overlap on one
  machine, the owner decision in the v0.6 revision notes), `td-review pr --tier 0 --format json
  --resolution-cutoff <merged_day> --config <corpus>/revid.yml --quiet` on the landed pair (E81: the merge day, one
  value for both revisions). Exit 2 reads `tool-error` (standard error's `error:` line the evidence, E116), and so does
  TD-Review killed by a signal (no exit code; the evidence names the signal); exit 3 or an `infra` arm reads
  `infra`; otherwise R00 and R11 decide `base-broken`, `head-broken` or `both-broken`, and
  both built reads `builds`, or `builds-with-repair` when EX-4's compile repair excluded a file or gave up a
  target (the repaired side keeps a cause, as the real-repository run counted it). `BuildCauseClassifier`
  gives each broken or repaired side one cause by ordered patterns, first match wins: `cutoff-failed` from
  TD-Review's own disclosure that the cutoff "could not be met" (E81), `dependency-resolution` from SwiftPM
  resolution and fetch errors (a binary target's archive that does not download among them), `platform` from
  unavailable modules (SwiftPM's `no such module` and the Swift Build system's `unable to resolve module
  dependency`), a known UIKit type named outside a platform condition (a fixed list, case-sensitive, so a
  package's own `UITheme` stays a compile error), a binary framework with no macOS slice, SDKs and deployment
  targets (tuning-1's first build read its iOS-only packages as `other` or `compiler-or-language` and a binary
  archive's 404 as `other` before these patterns; the affected PRs were rebuilt),
  `compiler-or-language` from a located compiler `error:` or a tools-version or PackageDescription error, then
  `cutoff-failed` from the disclosure that a side with no `Package.resolved` had its cutoff "not applied"
  because `swift package resolve` failed on the cutoff pins (§16 M0's own cause, "no Package.resolved and the
  cutoff fails"), else `other`. A cutoff "not applied" because the first, unbounded `swift package resolve`
  failed is no cause on a broken side: no pin was read, so no cutoff was attempted (tuning-1's three such sides
  read `cutoff-failed` before this rule, two with no manifest; their records keep it), and it is the evidence
  of a side read `other` only when nothing else is. The rule chosen: "not applied" on the cutoff pins means the
  build then resolves the same manifest itself, so that failure is the side's failure only when the build
  names nothing more specific; a SwiftPM
  line that locates it (a package that cannot be accessed, a host, a version, a clone) reads
  `dependency-resolution`, and a compiler or platform error reads as such, or §16 M0's dependency-resolution
  count would lose every repository without a lock file. A side that built, repaired or not, still records
  either cutoff disclosure as `cutoff-failed` (ahead of compile repair's reading unless a rule names a cause),
  its status staying `builds` or `builds-with-repair`, since E81 says M0 counts it as a buildability
  cause. Build diagnostics without a file (a linker or driver error) are
  matched by the patterns too but are never the located compiler error, so they read `other` unless another
  pattern names them, and an `other` side's evidence falls back to them. The deciding line is kept as evidence, scrubbed of absolute paths
  and escapes and capped at 300 characters. `build.json`, `build-timing.json` and `sheet.tsv` are written
  after each PR, so a stopped build resumes; an existing sheet is read (and refused when it does not read)
  before the first PR runs, so an unreadable sheet stops a build before TD-Review, not after each PR. Each entry
  records the landed pair TD-Review ran on (`landed_base`, `landed_head`): a re-screen may move a PR's pair (the
  pull ref fetched later turns `unknown` into `rebase`), and an entry whose pair the screen no longer names
  reads `stale-pair` in the sheet with no causes, is printed by `screen` and `build`, is rebuilt on a tuning
  draw, and is kept on an evaluation draw, whose recorded pair is the one its status counts for.
- *Mechanics.* `docs/corpus/` holds `contamination.json`, `revid.yml`, `frame.json`, `frame-repos.jsonl`,
  `prs/<database_id>.json`, `ledger.json` and per draw `draws/<name>/{draw.json, screen.json, build.json,
  build-timing.json, sheet.tsv}` (formats in `docs/corpus/README.md`). JSON is pretty-printed with sorted
  snake_case keys and a trailing newline, JSON Lines one compact sorted-keys object per line, every array in
  the order its format states (sorted unless stated otherwise; `merge_parents` stays in parent order, since
  the first parent is the landed base; draw.json `repos` by rank; screen and build `prs` in draw order;
  `ledger.json` `draws` in creation order), absent values omitted rather than `null`; timing lives only in `build-timing.json` (NFR-1, as E94 keeps
  TD-Review's). The sheet is one row per drawn PR in draw order with the screen and build columns and the empty
  key columns `va7_pr_type_labeller_1`, `va7_pr_type_labeller_2`, `va7_pr_type_adjudicated` (E118), `notes`; every field has tabs, CR and LF
  replaced by a space (NFR-14's spirit), and a field holding a `"` is quoted as spreadsheets quote it.
  `test_declaration_diff` puts SW-9's two screen fields in one word: `inherited-field` when
  `inherited_field_diff` differs (the test declarations are then not compared), else `test-declaration`,
  `none` or `not-compared`. A sheet read back must be UTF-8 (UTF-16 with a byte-order mark is decoded; a
  UTF-8 byte-order mark is dropped) with the `pr` header and every key column, or it is refused rather than
  read as empty key columns. It is read as spreadsheets write it: a quoted cell may hold tabs and line breaks
  (they become spaces) and `""` reads as `"`; a quoted cell left open, or a data row whose first field is not
  a PR id, is refused, so a cell a spreadsheet split across lines is never cut to its first line.
  Regeneration refuses key columns for a PR the draw does not have.
  No TD-Review row, cell or finding ever reaches it, so VA-7's labels stay
  independent of the matrix. Draw, screen, build and `corpus sheet` regenerate it, keeping the key columns
  already filled in, by PR id. `--corpus` overrides the default `docs/corpus` of the repository holding the
  current directory (`CorpusLocation`). Every refusal, missing input, git or host error exits 2 with one
  `error:` line (RP-8's mapping, usage exit 64 read as 2, as `td-review` does), and `corpus ledger` refuses a
  `--corpus` directory that does not exist rather than reading it as an empty ledger; a replay mismatch
  exits 1, and a fetch that could not get everything fetches the rest and exits 3. Every
  fixed output string passes the deny list (FI-9).
- *Safety.* `corpus build` runs third-party manifests, build plugins, macros and tests as the current user
  (§10.3, NFR-8, NFR-9; NFR-10's mechanism, a throwaway VM, is not built into TD-Review), so `docs/corpus/README.md` says to run it
  in a VM without credentials, clipboard sharing off (a separate macOS account is weaker). Frame, draw, fetch and screen run nothing from a
  corpus repository.
- *Tests.* `SplitAssignerTests` (determinism, the share, contamination forced to tuning),
  `DrawSelectorTests` (purity and byte-identical `draw.json`, an unrelated candidate not reordering the
  ranking, inclusion integers, disjointness across draws), `LedgerTests` (creation order, a name never twice,
  opened once), `PullRequestEnumeratorTests` (bot, revert, non-default and retired base, no merge commit,
  outside the window, pagination, a not-found, FORBIDDEN or identity-changed repository, an unavailable file),
  `FrameBuilderTests` (canned GraphQL with a not-found alias and its error, a FORBIDDEN alias, another error
  stopping the frame, a renamed repository, duplicates), `GitHubCLIHostTests` (502, 503, 504 and GraphQL's
  timeout retried, the rate-limit delays), `RunSheetTests` (sanitising, empty key columns, CR and CRLF lines,
  UTF-16 and unreadable sheets, quoted multi-line and doubled-quote cells, an open quote, a stray row), `CorpusCodingTests`, `CorpusOperationsTests` (frame, draw, offline draw and
  replay against a fake host; an unreachable, inaccessible or identity-changed repository, another host
  error, an orphan draw directory, a failed write restoring the ledger, a ledger changed during the fetch, a
  name outside `draws/`, an open window, a changed frame, one that cannot be recomputed),
  `ToolIdentityTests` (the dirty flag: corpus outputs ignored, its inputs and code not),
  `CorpusGitEnvironmentTests` (the removed variables, the pinned configuration, a global `insteadOf`
  ignored), `MergeMethodInferenceTests` (merge, squash, rebase of three commits, a rebase whose context
  changed, a rebased branch with a merge commit and the gitlinks fetch initialises for it, a partial match,
  unknown without the pull ref, a one-commit PR, fast-forwards of a linear branch and of a "merge main into
  feature" head, an ambiguous fast-forward) and `PRScreenerTests` (classes, manifests, a non-static manifest, a first
  property-test library, randomised changed rows, D23 `no-manifest`, `missing-commit`, `not-fetched`) on git fixture
  repositories, `FetchFailureTests` and `SubmoduleFailureTests` (a clone, commit, pull ref, update or
  submodule whose connection drops, through a runner that fails chosen git commands; the retries; an unknown message; git's messages), `FetchDrawTests` and `ScreenDrawTests` (local origins: pull refs, missing commits, submodules,
  refusal inside this or another work tree, the https-only transport, a symlinked submodule path, VA-7's
  no-test-change; a rerun byte-identical), `BuildCauseClassifierTests` (each cause on canned lines, precedence,
  unlocated diagnostics, a cutoff not applied yielding to a named cause, scrubbing), `BuildEntryReaderTests` (status mapping from hand-written TD-Review JSON with
  the real wire names, unlocated diagnostics, a signal), `BuildRecorderTests` (the exact TD-Review arguments,
  resume, toolchain, binary, configuration and rule-table refusals, the evaluation refusals without `--open`,
  from a dirty checkout and with a dirty or untracked draw directory, opening, a missing or rolled-back record,
  `--only` without a clone, an unreadable sheet before TD-Review, the landed pair recorded and a stale pair rebuilt
  on tuning and kept on evaluation, key columns kept across regeneration), `CommandSummaryTests` (the
  subcommands' lines, the default corpus location, a missing corpus directory) and
  `CorpusDenyListTests` (every string literal of the corpus sources). No test touches the network or a real
  TD-Review binary.

### Departures and questions for the PRD

- *"Ordinary"* is undefined in §13.3; the definition above (default-branch base, no bots, no GitHub reverts,
  a merge commit, a 730-day window) is a committed choice. Should the PRD define it, and should release,
  docs-only or backport PRs be excluded too?
- *"Run"*: here static screens may run on evaluation draws before their keys, and `corpus build` opens a draw.
  Does §16 M0's "Keys for the M1 draw committed before any tool run" mean the same?
- *Stratification and the pool check are deferred* until M0 has per-rule firing-rate estimates from the
  tuning split: the strata are recorded per PR and the inclusion integers per draw, but no stratified draw,
  population stratum sizes (they need the whole evaluation pool screened, a clone per repository) or check of
  the evaluation pool against the planned draws (and the revision notes' fallback, one final split opened
  once) is built yet.
- *Not collected*: VA-8's PR-branch commit lists (only `head_ref_oid` and `commit_count`; the reviewed pair
  needs the pull ref), VA-9 (b) and (c) (they need matrix reruns), changed-hunk coverage and mutation scores (VA-7, SM-13).
- *No pre-existing-failure screen*: tests that fail at every revision of a repository (the real-repository
  run's argument-parser and case-paths cases) are not recorded as their own column yet.
- *Clustering*: PRs cluster by repository, and evaluation draws may share repositories, while SM-1's Wilson
  interval assumes independent PRs. Should SM-1 read a cluster-robust interval, or cap k at 1 for evaluation
  draws?
- *The toolchain* is recorded per build and a draw is never built under two, but no exact toolchain is
  enforced (NFR-29); which 6.4.x line is "the supported toolchain" for M0's buildability share?
- *The split ratio* (300 per mille) and the tuning split's size (at least 10 repositories for NFR-15 and §16
  M0) are this decision's, not the PRD's.
- *Strata*: §13.3 names resource and snapshot paths as two strata, but the classification has one IN-6 class,
  `resource/snapshot`, and the screen declares no snapshot globs, so they are one stratum,
  `resource-or-snapshot-paths`.
- *Causes*: resource limits, timeouts and network failures read `other` unless a pattern names their line
  (SwiftPM's "Failed to clone repository" reads `dependency-resolution`, as tuning-1's E108 heads did; §16 M0
  lists five causes); a
  repaired build counts as built with a cause; a head-only failure (R11, E100) is an unbuildable PR like a
  base failure.

**E108. A supervised command gets only standard input, output and error, and capturing a command's output
leaves no descriptor open (NFR-7, EX-9, SW-20; amends E16 and E103).**
- *The problem.* Every Foundation `Process` capture (`ProcessSession`'s `ps` scan, `GitProcess`,
  `ScratchRuns`, the toolchain query, the corpus's `ProcessCommandRunner`) read its `Pipe` to the end and
  dropped it. Foundation leaves the read handle in an autorelease pool that TD-Review's threads never drain, so
  its descriptor stayed open for the rest of the run: one per git call, and one per second while any
  supervised command ran, since `SupervisedProcess` scans the session each second. `spawn` set no
  close-on-exec default, so every later command inherited them all. Measured on macOS 27.3: 13 descriptors
  open before three 5 s supervised commands, 49 after, and a child saw 50.
- *How it showed.* tuning-1's three apple/swift-homomorphic-encryption PRs (#196, #263, #291) recorded
  their heads as `dependency-resolution`, "Failed to clone repository", a different dependency each run.
  Both sides commit a `Package.resolved` and none changes the manifest; R00 built, then ran its tests and
  EX-9 reruns for 1,500–2,700 s, and R11's `swift build` started with thousands of inherited descriptors.
  Every fetch failed within 14–66 ms with `Failed to connect to github.com port 443 ... Couldn't connect to
  server` while a monitor in the same VM reached GitHub every 15 s throughout: the network was up, but
  the processes TD-Review started could not open a socket. No other tuning-1 PR supervised R00 for more than
  513 s, and every other unbuilt side has a platform, compiler or manifest cause that needs no fetch.
- *The fix.* `Pipe.readToEndAndClose()` (TDReviewCore) reads to the end and closes the read end; every
  capture uses it. `spawn` adds `POSIX_SPAWN_CLOEXEC_DEFAULT` on Darwin, so a command gets descriptors 0, 1
  and 2 (the file actions' `/dev/null` and log) and nothing else TD-Review holds, close-on-exec or not: a
  descriptor some other library leaks cannot reach a build or a test process either. Linux has no such
  flag; there the leak fix alone applies (M3).
- *Tests.* `SupervisedProcessTests` gives the test process a descriptor at 200 without close-on-exec and
  checks the command sees only 0, 1 and 2. `DescriptorLeakTests` runs 60 drained pipes, process scans and
  git calls, each kind in a process of its own (an exit test), and checks fewer than 5 more descriptors are
  open after them. Without the fix each reports 60 left open, and the command sees descriptor 200. Until #37
  they ran beside the other suites, whose own descriptors (up to about 60 at a moment, none left open) could
  fail the check or hide a leak.
- *The record.* tuning-1 was first built by the leaking binary, and a draw is built by one TD-Review
  (checkPins), so it was rebuilt whole with the fixed one, not `--only` the three PRs. The three PRs now
  read `builds`, and no other PR's status or cause changed: 100 builds, 4 builds-with-repair, 26
  both-broken, 2 head-broken, 2 base-broken (was 97, 4, 26, 5, 2).

## The fresh home's own keychain (NFR-15 study)

The NFR-15 study (`docs/m0-measurements.md`) measured searlsco/splint #32 at 91× a cold build + test: its
three Keychain tests read TIMEOUT in every pure arm and paid EX-9's reruns, while they pass in 0.18 s in
the account's own environment.

### Decisions

**E109. On macOS every test process's fresh home gets an empty keychain of its own as its default (§12.6,
EX-11, NFR-5, SW-20; extends E15).**
- *The problem.* A home that is a new, empty directory has no default keychain (#15 (4): -25307). With
  Keychain user interaction off, a file-based `SecItemAdd` then fails (-25308); with it allowed, as in an
  ordinary test, the call blocks (presumably on a "keychain not found" prompt; the VM ran without
  graphics, so none was seen) until the watchdog stops the test (SW-20's TIMEOUT). splint's `CredentialTests` (`SecItemAdd` / `SecItemCopyMatching` on
  the file-based keychain, no interaction flag) did that in R00 and R11.
- *Measured* (the Tart VM, macOS 27.0, `Probes/EnvProbe/Keychain/`): splint's `CredentialTests` under
  environments that differ from a plain `swift test` one way at a time, each capped at 60 s. They pass plainly
  (2.6 s of wall clock), and in 1.1–1.2 s with only `CFFIXED_USER_HOME` redirected, with TD-Review's stripped
  environment and the real home, and in a new session (the suite itself under 0.05 s). They block until the cap with only `HOME` redirected, with `HOME` and
  `CFFIXED_USER_HOME`, and with TD-Review's whole environment, with or without `CFFIXED_USER_HOME`. So the
  cause is `HOME`, not E15's stripped environment or E16's session. An item already in the login keychain
  reads -25300 (not found) under the redirect and 0 plainly: the developer's items are out of reach by name
  (the default and the search list), and reads do not block; a test that names the login keychain's path
  still reads them (#20, from inside a test process under E109), so this is no isolation (NFR-10).
- *The choice.* Before each test process (`SwiftArmRunner.swiftTest`) `TestKeychain` creates
  `Library/Keychains/td-review-test.keychain-db` in its home with an empty password, sets no lock timeout and
  no lock on sleep (so a long run cannot meet a locked keychain and its unlock prompt), unlocks it, and
  makes it the home's only user search-list entry and its default: five `/usr/bin/security` commands under
  the test process's own environment, run in order by one supervised `/bin/sh` script that stops at the first
  that fails, booked with the process's test time (E94). The script prints a line before each command. That
  line names the command in a warning and counts as activity, so each command gets the whole 30 s watchdog. A
  command that a signal ended reads as the shell's status, 128 plus the signal. A setup takes a median 0.8 s
  in real runs. Until #29 each command was supervised on its own and a setup took 4.45 s, nearly all of it the
  supervisor's polling and process listings (`Probes/CostStudy/sweep/README.md`); the commands themselves take
  under 0.1 s. A test's
  items land there and go with the arm's workspace; the account's search list and default are unchanged
  (checked before and after). `list-keychains` and `default-keychain` write the home's
  `Library/Preferences/com.apple.security.plist`, and when that directory is missing they exit 0 and
  record nothing, so `TestKeychain` creates both directories first and checks the file afterwards. A step
  that fails, or a missing preferences file, gives the arm one warning ("the test keychain could not be set
  up (E109): …", naming the command and how it ended), and the tests run anyway. The runner keeps the first
  failure in any of its processes, reruns and repeats included, and the pipeline takes it into the arm's
  warnings after each phase: the arm's run, the pure partner's selection run ("selection run: …") or its
  repeats ("repeats: …"). Other platforms do nothing. The locale probe (E102) reads no
  keychain and gets none.
- *Alternatives.* Keeping the developer's `HOME` would let tests read and write the login keychain by
  default, which §12.6's fresh home exists to prevent (a test that names its path still reaches it, #20). Turning user interaction off is a process setting TD-Review cannot make
  for the test process, and it would turn the hang into a -25308 failure. A keychain named
  `login.keychain-db` is found with no preferences file, but `unlock-keychain` rejected its empty password
  in the VM, so the explicit default is used.
- *What changes.* The header's fresh-home control says "on macOS with the home's own empty keychain as its
  default (E109)". The fingerprint, the keys and the JSON schema are unchanged. splint #32 reran under the
  study's protocol in 57.4 s against an 11.7 s cold reference (4.91×), with no rerun and no repeat (was
  1,032 s, 91×).
- *Tests.* `TestKeychainTests` checks the commands, the script that runs them and the step a warning names. On
  macOS it sets the keychain up in a temporary home under `testEnvironment`: the keychain and the preferences
  file exist, `security` reports it as the home's default and only entry, an item written with no keychain
  named lands in it, and the account's default and search list are the same before and after. A second setup in
  the same home, whose path holds quotes, spaces and a `$`, stops at `create-keychain`, and the warning names
  it and its status (#29). A command that hangs is not tested.

## The watchdog's view of a Swift Testing run (SW-20 follow-up)

The NFR-15 study left apple/swift-homomorphic-encryption #291 bounded, its Tier 2 run read as passing tests
stopped by the 120 s watchdog. The follow-up (`docs/m0-measurements.md`, "SW-20's watchdog on a real
package") kept the report and found, besides six slow tests, that TD-Review's watchdog saw no Swift Testing
progress at all (E110) and, in the rerun with E110, that tests of the test processes SwiftPM starts after the
watchdog fires read as running (E111).

### Decisions

**E110. A Swift Testing run's activity is its test targets' live event streams under the test process's
`TMPDIR` (SW-20, EX-9, NFR-7; amends E16).**
- *The problem.* E16 counts as activity the log growing, the event-stream file growing ("SwiftPM writes it
  as tests end"), and the session's processes changing. Under `--build-system swiftbuild`, the build system
  TD-Review passes (`SwiftWorkspace.buildSystem`) and SwiftPM 6.4's default, that is not so: the
  `--event-stream-output-path` file does not exist until `swift test` exits, and the console log stays empty
  until then. Each test target runs in a testing helper of its own, one after another, and writes its events
  to `$TMPDIR/swiftpm-test-output-.XXXXXX/event-stream-N-<target>.jsonl`, which SwiftPM merges into the
  channel file at the end. So the only activity TD-Review saw during a Swift Testing run was a helper starting
  or exiting, and the watchdog bounded each test target's whole run at 120 s rather than a silence between
  test events. EX-9 asks for a per-test watchdog. XCTest under `--parallel` was not affected: each test
  is a process.
- *Measured.* `Probes/CostStudy/watchdog/stream-grow.sh` (its own two-target package, on the host): the
  channel file absent and the console at 0 bytes until the exit at 26 s, while the per-target streams grew
  at 3, 10, 11 and 18 s under the run's `TMPDIR`. On apple/swift-homomorphic-encryption #291 (the NFR-15
  study's bounded PR, `docs/m0-measurements.md`, "SW-20's watchdog on a real package") each pure arm's first
  run was stopped at about 133 s and 53–60 tests then ran alone, with 32 and 34 UNATTRIBUTED cells. Rerun with
  E110 (same protocol and VM): the first runs went on to 411 and 512 s, 32 and 35 tests ran alone, 18 and 13 cells
  were UNATTRIBUTED, and `td-review pr` took 6,722 s rather than 6,106 s.
- *The choice.* `ProcessRequest.activityDirectories` (TDReviewCore, language-neutral): each `ActivityDirectory`
  names a root and a subdirectory prefix, and `ActivityWatch` counts as activity any change in the set or the
  sizes of the entries (files and directories) under the root's matching subdirectories, at any depth, checked at every poll
  (0.2 s) with the fixed paths. `SwiftArmRunner.swiftTest` passes the test process's own `TMPDIR` (E15 makes
  it fresh for every process) with the prefix `swiftpm-test-output-` (`SwiftArmRunner.liveStreams`), next to
  the channel file. A Swift Testing run is now stopped only after the watchdog's seconds with no test event
  (a test starting, a case, an issue, a test ending) and no other activity. The rest of E16 is unchanged.
- *What it does not change.* A test that records no event while it runs is still silent for its whole
  run: #291's six longest tests (218–8,081 s in debug) still read TIMEOUT alone at the default 120 s
  (SW-20's question, for the PRD); two of them read FLAKY(2/3) in R11 of the E110 rerun (stopped twice alone, passing once in a run not shown as alone). Files the tests
  themselves write under `TMPDIR` are not activity. After the watchdog fires, tests that a helper SwiftPM starts
  later began before the watchdog's next session scan still read as running when the run was stopped; that was a
  separate defect, reproduced on a probe package and the likely cause of #291's 13–18 UNATTRIBUTED cells, fixed by
  E111 (`docs/m0-measurements.md`, "Defects and PRD questions found").
- *Alternatives.* Watching the whole `TMPDIR` would count SwiftPM's lock files and the tests' own temporary
  files, so a hung test that keeps writing a scratch file would never be stopped. Running the tests under SwiftPM's
  native build system is deprecated in SwiftPM 6.4 and would differ from the builds TD-Review makes (whether it
  writes the channel file as it goes was not measured). Raising the default watchdog would also lengthen every real hang.
- *What changes.* The fingerprint, the keys, the JSON schema and every report string are unchanged. On a
  Swift Testing target that runs longer than the watchdog the first run and the together reruns now go on while
  its tests end, so fewer tests run alone and fewer end UNATTRIBUTED. A first run with a silent test now lasts until
  its target has gone the watchdog's seconds without an event, so a run can take longer (#291: 10 % longer, with
  four EX-5 repeat runs per arm, two each for the two borderline tests).
- *Tests.* `SupervisedProcessTests` runs one long-lived process (so the session's processes do not change)
  that appends to a file every 0.5 s under a 1.5 s watchdog: under a matching subdirectory it is not stopped,
  under another it is. `WatchdogActivityEndToEndTests` (`TD_REVIEW_E2E=1`) runs tier 0 on a package with a target
  of six serialized 2 s tests and one with a test silent for 8 s, under a 5 s watchdog: the six pass, the
  silent test reads TIMEOUT, nothing is UNATTRIBUTED, and at most 2 tests run alone in each arm (4 without
  E110).

**E111. After the watchdog fires, a test process that started later was not running: its tests wait in the
pool (SW-20, EX-9, SW-19, NFR-1; amends E101; amended by E121).**
- *The problem.* E16's watchdog kills the command's descendants, not `swift test`, so SwiftPM can still merge
  the event streams at its exit. Under swiftbuild SwiftPM runs each test target in a helper of its own, one after
  another, so once the hung helper is killed it starts the next, and the watchdog kills each new one at its next
  scan of the session (every 1 s). Tests a helper started before that kill end in the stream as started and never
  ended, and E101 read them as running when the run was stopped: a fresh one ran alone for nothing, and one that
  had already run alone was set aside, UNATTRIBUTED. A helper killed before it listed its tests left them out of
  the reading altogether, and the first run, which takes as pending only the tests its reading lists, never
  reran them: NOT-RUN.
- *Measured.* A probe package through TD-Review's own pipeline (tier 0, a 5 s watchdog): a target of two serialized
  tests silent for 8 s, which SwiftPM runs first (it ran its targets in reverse order of name), and a target of four
  1 s tests. The four read UNATTRIBUTED in both arms, with 6 tests run alone rather than 2. E110's own end-to-end
  package read its six 2 s tests NOT-RUN in R11 in 2 of 5 runs with the reader change alone: the later helper had
  been killed before it listed them, so the first run never made them pending. On
  apple/swift-homomorphic-encryption #291 the E110 rerun left 18 and 13 UNATTRIBUTED cells, quick tests in the
  targets SwiftPM runs after the slow ones. Rerun with E111 at 34272a0 (where a stopped first run made every unread
  candidate pending; it differs from the module rule below only for an entry compiled out of a module listed in full,
  and #291 has none: no entry read NOT-RUN in round 1 or with E110, nor UNATTRIBUTED here), none is UNATTRIBUTED and those tests all pass, tests run
  alone fall from 32 and 35 to 6 and 5, rerun processes from 34 and 37 to 9 and 8, and `td-review pr` from 6,722 to
  5,331 s (`docs/m0-measurements.md`, "SW-20's watchdog on a real package").
- *The choice.* `ProcessOutcome.stoppedAt` (TDReviewCore) records the wall-clock time the watchdog fired, read just
  before the kill. `SwiftTestingStreamReader.read(_:stoppedAt:)` keeps each segment's `runStarted` time (the
  event's `instant.since1970`, `StreamInstant`), and in a segment that started after the stop a started test reads
  `notStartedWhenProcessDied`, so E101 puts it in the pool and the next together run gives it an outcome. In the first
  run of a stopped `swift test` (`SwiftArmRunner.runSwiftTesting`), the candidates the reading does not hold of a
  module no segment listed in full (`SwiftArmRunner.unlisted`) are pending and not started too, as E101
  already treats tests missing from a stopped together run. A segment that reached `runStarted` had listed all its
  tests (a Swift Testing process lists them first, E5; `ProcessSegment.listedAll`), so its modules keep their unlisted
  entries out: the inventory holds tests of every `#if` clause (D15), and one compiled out of the binary still reads
  NOT-RUN. A process killed while it listed leaves its module's other entries pending. A segment without a time, and
  every run the watchdog did not stop, read as before.
- *What changes.* Fewer tests run alone after a stop, and tests of later test processes get outcomes from a together
  run rather than UNATTRIBUTED or NOT-RUN. A module no process listed in a stopped first run and that no later run
  lists either (a test target whose every test is compiled out) now ends UNATTRIBUTED, where it read NOT-RUN. The
  fingerprint, the keys, the schema and the report strings are unchanged.
- *Why the clock.* The order of segments does not say which one was running when the watchdog fired: a helper
  that crashed earlier also leaves an incomplete segment, and its running tests are rightly suspects. A helper
  started after the stop has its `runStarted` after the stop on the same machine's clock, and one that started before
  it was running when it came, whatever its order.
- *What it does not change.* XCTest: under `--parallel` a test process started after the stop and killed reads
  "ended without a test result" and is rerun alone (`runXCTest`), within the rerun limit; past it, UNATTRIBUTED as
  before (rerun in overtime since E121).
- *Tests.* `SwiftTestingOutcomeMappingTests` reads three dead segments, started before, after and with no time,
  against a stop: only the second's started test reads not started. `UnlistedAfterStopTests`: of a stopped reading
  with one module listed in full, one listed by a process that died while listing and one not listed, the second's
  unread candidates and the third's are pending, not running, in key order. `SupervisedProcessTests` checks the stop
  time lies between the watchdog's timeout and the command's exit, and is `nil` without a stop.
  `WatchdogActivityEndToEndTests` (`TD_REVIEW_E2E=1`) runs the probe package above: the four quick tests pass in both
  arms, the two silent ones read TIMEOUT, nothing is UNATTRIBUTED, and exactly 2 tests run alone (without E111 the
  quick tests read UNATTRIBUTED, or NOT-RUN when their helper is killed before it lists them).

## XCTest on Linux (SW-26)

The Linux stream measurement (`docs/m0-measurements.md`, "SW-26, OQ-11: the event stream on Linux") found Swift
Testing's stream the same on both platforms and XCTest's console unread on Linux: every failure, thrown error and
crash read FAIL(outside) "failure".

**E112. XCTest's Linux console is read in its own dialect, and its outputs are matched to xUnit's failures in order
(SW-26, SW-3, NO-2, NFR-1; amends E9, E11).**
- *The problem.* Linux runs swift-corelibs-xctest. It prints `Class.method` where Apple's XCTest prints
  `-[Module.Class method]`, an error thrown out of a test as `<EXPR>:0: error: Class.method : threw error "…"`, and
  SwiftPM's crash line names the test without `-XCTest`. Its lines never name the module, so two test targets with the
  same class and method cannot be told apart from a line alone.
- *The dialect is the platform's.* `XCTestConsoleDialect.host` is `darwin` or `corelibs` by `#if`, not by looking at the
  console: tests of log parsers print the other platform's lines. The `darwin` path is E113's.
- *Whose output it is.* SwiftPM's `ParallelTestRunner.run` (6.4.4) keeps finished tests in one array, prints the output of each
  failing one in that order and returns the array that xUnit is written from. So the outputs are in the order of xUnit's failures, though
  some may be missing. An output names its test (`Class.method`), or only its class when the process ended in `class func setUp`, and
  `CorelibsOwners` gives it to a failure when only one can be its own. A failure left without an output reads FAIL(outside) with xUnit's message, as
  before, and a warning names it: guessing would give one module's evidence to another. A test SwiftPM's crash line names is
  CRASH all the same. A process that exits in `class func setUp` reads FAIL(outside) with a warning, as on macOS: no test of it had started.
- *What a test prints is not XCTest's word.* Between a test's `started` line and its end only an issue naming that test and its own last
  line count; everything else is its log, or the rest of the last message. The next process starts at
  `Test Suite 'Selected tests' started at`, which ends a test that died without a last line (CRASH, as on macOS). While a
  test runs that will still print its last line, such a line is one it printed.
- *Lines joined and out of order.* XCTest writes to stdout and the runtime to stderr, and SwiftPM reads the two separately, so
  a trap's lines can precede the first line of their process, and text without a line end can precede any of XCTest's.
  XCTest's lines are therefore found anywhere on a line. `XCTestIssuePath` takes the path from the package root, a test module's
  `#fileID` spelling or `<EXPR>`. `CorelibsProcesses` gives what follows the end of one output to the next process, and
  `CorelibsOutputEnd` finds that end.
- *Where an output ends.* SwiftPM writes one empty line after an output. XCTest's lines end their line, so the end is looked
  for only after XCTest's last one: an empty line the test printed before it ends nothing. The end is the empty line right after the closing
  summary, the one after the backtrace's own empty line, or else the last empty line before the next process's report. That last
  rule is a guess. Lines a process writes to stderr before its first stdout line, or after its summary, can read as the neighbouring test's log when
  empty lines stand among them.
- *How the process ended decides which report is its own.* A process SwiftPM reports no crash of left no report, so one after its summary is the next
  process's. After a signal the report is one that signal can leave: a `SIGSEGV`'s is no trap's,
  and a plain stack trace is a trap's or, when its second frame is the runtime's own error function (a read of a destroyed `unowned` reference), a `SIGABRT`'s. One before
  XCTest's last line ends nothing: a test can print a backtrace. SwiftPM's crash line names the module and the
  output does not, so where failures of one name ended differently `CorelibsAttribution` reads the outputs twice: first to find whose they are, then
  with the owner's signal. The second reading counts only when it finds the same outputs.
- *SwiftPM's crash lines* are taken out first (`CorelibsCrashLines`), since they can land inside another test's output. There only a line that names a
  failing test of the run is SwiftPM's, and it counts whatever that test's own output says: a process that fails its test and dies of a signal at its exit can
  leave no report. So a test that prints such a line for a test failing in the same run makes that one read CRASH.
- *A dead test ends at its namesake's output.* A test still running at the next process's first line may have printed that line. It did not
  when a `started` line of its name is missing and another test's only one comes before its own last line (`CorelibsMarkOrder`): that last line is a namesake's, whose
  `started` line SwiftPM dropped.
  Where the text stands still varies from run to run, so a failure's detail lines may too when a test writes to stderr.
- *A child process's crash is not the test's.* A child leaves the same `Fatal error:` line and backtrace. `CorelibsDumpScan` takes
  a backtrace for the test process's own only when its images name a runner SwiftPM reported a crash of or, with no images, its main thread
  (Linux keeps 15 bytes of a thread's name) or a frame of the plain stack trace does. It reads both headings, `*** Program crashed: … ***` and
  `*** Swift runtime failure: … ***` (a trap the compiler inlined, such as an overflow, which prints no `Fatal error:` line), backtraces
  SwiftPM dropped the end of, and stack traces another line interrupts, whose frames it joins by their numbers.
- *Lines SwiftPM drops.* Up to 6.4.4 SwiftPM decodes each piece of at most 4,096 bytes by itself and drops one that is not valid UTF-8, or that splits a
  character (swift-package-manager issue 10636; fixed on `main` and `release/6.5.x`, not in 6.4). XCTest's lines in that piece go too. A
  process that printed XCTest's closing summary does not read CRASH unless SwiftPM reports a signal, whatever line is missing: it reads
  ERROR when every failure that summary counts is unexpected (a thrown error), else FAIL(outside). When the summary counts more failures than
  the console shows, a warning says so. So a failing test that prints non-ASCII text can read FAIL@A in one run and FAIL(outside) in the
  next, and one whose summary is dropped as well still reads CRASH. On macOS it can take XCTest's lines too (E113).
- *A stopped run (E111).* A failure the console says nothing about may be a process the watchdog stopped before it printed, so
  `SwiftTestRun.settled` has it rerun alone, on both platforms. It used to read FAIL(outside). The tests that ended without a result are rerun
  first, so that the one that hung is within the rerun limit; what is past the limit reads UNATTRIBUTED (since E121, past the overtime), since it may be a healthy test.
- *Thrown errors.* A message starting `threw error "` is the thrown error (ERROR), whatever XCTest's unexpected count
  says: `XCTAssertEqual threw error …` is an assertion's, FAIL@A. `<EXPR>:0` is no location, so the issue gets the
  test's declaration with E9's detail line, where macOS names the line that threw.
- *Crash logs (E11).* Linux prints a symbolicated backtrace by default: the crashed thread, then every other thread, the
  registers and the images, 8 KB or more after the `Fatal error:` line, so the 4 KiB tail held neither. `SwiftBacktraceTrimmer` keeps
  the crashed thread's frames up to 2 KiB, says what it left out, and blanks the addresses and thread numbers, which differ from
  run to run (a near-null fault address stays). It applies to both frameworks' logs on every platform, and cuts only a whole
  dump, from its heading through a crashed thread to `Backtrace took`: lines a test printed that look
  like part of one stay. `CorelibsCrashLog` first mends a dump SwiftPM dropped lines of. The addresses of the runtime's signal line, its headings and its messages about a
  failed cast, a destroyed `unowned` reference and an exclusivity violation are blanked with or without a dump, and those of the numbered frames when a `Current stack trace:` line is there, which Linux prints
  with the backtracer off.
  On Linux `CorelibsCrashLog` puts the test process's own report after everything the test printed, since the two streams' order varies (NFR-1) and 4 KiB
  of printed text after the `Fatal error:` line would push it out. A trap in `class func setUp` or `tearDown` keeps its report too.
- *A cut-off xUnit file.* Linux's `XMLParser` accepts a file that ends inside an element, so its missing tests would have
  vanished from the reading. `XUnitParser` counts the open elements and rejects such a file, as macOS's parser already did.
- *TD-Review on Linux.* It did not compile: glibc's header hides `POSIX_SPAWN_SETSID`, so `SupervisedProcess` spells its value there. With that,
  6.4.4 on Ubuntu 24.04 (arm64) builds TD-Review, its test suite runs, and `td-review pr` at Tier 2 reads a package of two XCTest
  targets with the same class and method names as intended (`docs/m0-measurements.md`).
- *What Linux itself loses.* No reader can recover these: a failure in `class func setUp` or `tearDown` is not
  reported (the test reads PASS); an `XCTestCase` subclass that declares no test of its own runs none of the tests it
  inherits (NOT-RUN); no subclass runs those of a base class in another module, which TD-Review's inventory does not list on
  either platform (D21), so no row shows it; and a nested `XCTestCase` class stops the test build. `stack_frames` stays false (SW-3): the frames are evidence in a log.
- *Open on macOS.* `Asynchronous wait failed: …` beside a thrown error reads ERROR there, since E9 takes any
  issue that is not an assertion's for an exception when the unexpected count is above 0. On Linux it reads FAIL@A.
- *Tests.* `Probes/XCTestConsoleProbe` has 47 tests in two targets with a class of the same name, captured on macOS and Linux with 6.4.4;
  `XCTestConsoleProbeTests` checks every outcome on both, and on Linux the evidence of the namesakes, the thrown
  errors, the printed lookalikes and the crash logs. `LinuxStreamProbeTests` reads StreamProbe's Linux captures to macOS's
  outcomes. `CorelibsConsoleTests`, `CorelibsOwnersTests`, `CorelibsOutputEndTests`, `CorelibsInterleavingTests`,
  `CorelibsEvidenceTests` and `CorelibsMisleadingLinesTests` (the reviews' findings) and `SwiftBacktraceTrimmerTests` cover the lines, the order, the missing output, and the joined and out-of-order lines of real runs;
  `StoppedXCTestRunTests` and `WatchdogActivityEndToEndTests` (TD_REVIEW_E2E=1) cover the reruns.

**E113. On macOS XCTest's lines are found after text a test left unfinished, and a running test is believed only about itself
(SW-3, NO-2, NO-3; amends E9).**
- *The problem.* Apple's XCTest writes its console to stderr. Text a test wrote before it without ending its line (`connecting... ` on
  stderr, or on stdout when flushed) stands in front of XCTest's next line. The reader found a test's lines only at the start of a line and took all
  before an issue's `:line: error:` as its path. So a failed assertion read CRASH when the text came before the test's last line, and
  FAIL(outside) when it came before the issue. A test that exited after such text from `class func setUp` read FAIL(outside), not CRASH.
- *Anywhere on a line.* `DarwinConsole` finds a test's first and last line (`XCTestConsoleMark`), an issue and a process's first and last suite
  line after any text. That text goes to the test's log, and to the details of the issue before it, as printed lines do. XCTest ends its
  lines, so a mark counts only at the end of its line.
- *Where the path starts.* `XCTestIssuePath`, shared with Linux (E112), takes the last place the package root is spelled (with or without `/private`),
  since the text may name a file of the package itself; then E112's other spellings; then, for a file outside the root, the last `/` after a space.
  With a root of one directory (`/app`) the path starts at the first such place in its word, so `/app/app/A.swift` stays whole. On Linux, text that ends
  in a file of the package hides a `#fileID` path after it (`reading /r/w/a.json T/K.swift`), which reads FAIL(outside): looking for the module first would misread
  directories with spaces.
- *A running test is believed only about itself.* Looking anywhere on a line would also believe more of what a test prints. So between a
  test's first line and its last, only an issue that names it counts, and everything else is text it printed, such as another test's lines. Before, those lines
  went to the other test. A test has no last line when its process died: another failing test's output starts first. A copy of such an output does not count,
  and it is a copy when that test's first line stands elsewhere too. A test's last line is the last one before the next process starts, since a child process
  that runs the same test prints one too.
- *A test that died* has no last line to end what it printed, so XCTest's lines after its first one are checked. Another test's first line counts only when it is the only one,
  its issue and last line only when SwiftPM dropped that test's first line, and the closing `Selected tests` line only when its counts follow. All else is text of the test that died.
  A test whose last line was read is never opened again. Two limits: a test that prints its own last line, or XCTest's closing lines with their counts, and then exits does not read CRASH, and neither does one that
  exits before an output of which SwiftPM kept only the closing lines. Each reads by the issues it has, FAIL(outside) with none.
- *A dropped last line.* XCTest's closing `Selected tests` line shows that the process ended by itself, so a test whose own last line SwiftPM
  dropped does not read CRASH, as on Linux. SwiftPM 6.4.4 drops a piece that is not valid UTF-8 on macOS too. A test that writes such bytes to stderr beside a failed
  assertion can lose XCTest's issue line, and reads FAIL(outside), or every line after the bytes, and reads CRASH: that console is the same as one of a process that exited.
- *Expected failures.* `Expected failure … but none recorded` reads XPASS also when the test prints after it. Any line
  printed later used to make it ERROR.
- *Tests.* `DarwinConsoleTests` has the shapes of real runs. `Unfinished.swift` in `Probes/XCTestConsoleProbe` is captured on both platforms, and
  `XCTestConsoleProbeTests` checks its outcomes and locations.

## Names of accounts and processes in the evidence (NFR-1, NZ-1)

Found by the run of 20 real PRs on Linux and macOS (`docs/m0-measurements.md`, "Twenty pull requests of real packages").

**E114. The home directory reads `<home>` (NFR-1; amends E89 and E93).**
- *The problem.* E93 kept toolchain paths, since one in `/Applications` names only the toolchain. An Xcode, a toolchain or SwiftPM's
  caches can also be under the home directory. XCTest's crash line (`Process '/Users/<name>/Xcode.app/…/xctest …'`) and a failed build's log then put
  the account's name in the JSON, the terminal report and the PR comment, and differ between accounts.
- *The scrub.* `MachineRoots` (E93's `TemporaryRoot`, renamed) holds the temporary-directory root and the home directory, which is `HOME` and the account's
  own from the password database. It replaces them by E93's rule: only a whole path prefix, in every spelling, before NO-2's bound. The rest of the path stays,
  so `<home>/Xcode-27.3.app/Contents/Developer/…` still says which Xcode. The run's scratch directory and the package root are replaced first. Of two roots, one inside the
  other, the inner one is replaced; a directory that is both reads `<tmp>`. A path that is not absolute is no root, for `TMPDIR` too.
- *Locations.* The scrub now covers an issue's location when it is absolute. One outside the package, such as an interface file of the toolchain, kept its
  path. A cell's issues are sorted again after the scrub, since `<home>/…` sorts elsewhere than the path did.
- *Linkage.* Why WL-1's linkage was not built is git's message, which names the checkout's directory. It is now scrubbed like the arms.
- *The corpus.* `EvidenceScrubber` cuts a path under `<home>` to `<abs>/<file>`, as it did when the path was spelled out.
- *Limits.* With the home directory `/root`, as in many Linux containers, a text `/root/…` that is no file path reads `<home>/…` too, as `/tmp` does since E93;
  the XML closing tag `</root>` does not. A path that a test escapes or puts in markup (`\/Users\/me`, `"a\n/Users/me"`, `<string>/Users/me</string>`) keeps its spelling, and so does one after
  `/System/Volumes/Data`.
  `--config`'s file is printed as the caller spelled it. A name that a test prints outside a path is the test's own text.
- *Tests.* `HomeDirectoryScrubTests`, `TemporaryRootScrubTests`.

**E115. Swift's `$…` addresses do not split a group (NZ-1).**
- *The problem.* `String(reflecting:)` of a private or local type spells its context as an address, `T.(unknown context at $1083b1784).P`. It is another one in
  each process, and XCTest runs one process per test under `--parallel`, so one cause in several tests could become several groups.
- *The rule.* `MessageNormaliser` blanks the address after `unknown context at `, as it does `0x…`. No other `$` is touched, since `$100` is a value. The evidence
  keeps the address, as it keeps `0x…`.
- *Tests.* `MessageNormaliserTests`, `FindingsEngineTests`.

**E117. A row CL-8 reclassifies keeps its links (CL-8, WL-1; amends E42 and E45).**
- *The problem.* Links are built before any test runs and stored with the row's class (E45), here Modified-structural. CL-8 then makes the row Modified-assertive, and
  every lookup asked for links of that class and found none. So the row read "no changed symbol referenced" and claimed no hunk: a new test linked to the same hunk read N3
  raised to suspicious, "which no N1/M3/M5/M10 row links", and a dropped one read X1, not X1r.
- *The rule.* A Modified-assertive row with no entry of its own class takes the one stored under Modified-structural. The class is stored to keep apart the Dropped and the New row
  of a D2 collision, which share a key. A Modified row has the same key at both revisions, so no other row has it and the entry is the row's own. No other class reads another's links.
- *Found by* writing CL-8's scenarios (#32).
- *Tests.* `ClassifierContradictionLinkageTests`; `Specs/Features/rules/classifier_contradiction.feature`.

**E119. A result reaches the row of the declaration that ran (ID-3, SW-5; amends E17, E18 and E90).**
- *The problem.* Two kinds of test lost their results. Rows name a test target as the manifest does (`My-LibTests`), and both runners name the module SwiftPM builds it as
  (`My_LibTests`), so every row of such a target read NOT-RUN. And declarations that share a key and a file, in practice the two branches of an `#if`, share one result: with
  Swift Testing both rows took it, so a test that was never compiled read PASS; with XCTest, whose results name no file, neither row did and both read NOT-RUN.
- *Module names.* Rows, gates, repair and reports keep the target's name. `TestModuleNames` translates where a runner is met: `--filter` patterns, the runner ID of a test taken
  from the inventory and `#fileID` paths use the module's name, and both readers give a result's key the target's name back, from the arm's own inventory. The module name is SwiftPM's
  `c99name`: each character C99 does not allow in an identifier becomes `_`, and so does a leading digit. `TestModuleNamesTests` holds what `swift package describe` printed at 6.4.4.
  Outside ASCII the characters are C99's Annex D, held in `C99Identifier` as SwiftPM's own table has them; `swift package describe` at 6.4.4 keeps exactly these of U+0001 to U+2FFFF. Before, the rule
  approximated the table by Unicode's identifier characters, so every test of a target named `ẞTests` read NOT-RUN (#35); Swift Testing's results got only a `no inventory entry` warning, XCTest's none.
- *Swift Testing's twins.* The runner gives the line of each test, so a row whose key several declarations of its file share takes the result on its declaration's lines, and reads NOT-RUN
  when there is none. Overloads in one file now each read their own outcome too; E18's INFRA is left for results without a line.
- *XCTest's twins.* Nothing XCTest reports says which declaration ran. When the run reported fewer tests of a name than the tree declares, each of those rows reads INFRA with the outcome and the two counts. A
  declaration that has a cell of its own (DNC after repair) does not count: what is left is the others'. Giving the outcome to both rows would report a test that never ran, and NOT-RUN would hide
  one that did. Deciding which branch is compiled needs the build's conditions (SW-17) and is not attempted.
- *One row each.* EX-5's repeats, the hybrid's selection and EX-9's reruns go by the declaration and not by the key. A row whose class the hybrid does not run keeps its full run's cell even when a
  row with the same key was selected (EX-6). When a run wrote no readable results and its tests are rerun from the inventory, a declaration the binary does not hold takes no namesake's result, from its
  file or another: once a rerun lists its module with a namesake and without it, it reads NOT-RUN and is not rerun again, since its filter selects the namesake each time. XCTest twins are rerun once. A failure on either twin's lines is at an assertion,
  and one with no location is not placed at either's declaration.
- *Limits.* On macOS, 6.4.4's default build system cannot sign the test bundle of a target named with a composed letter such as `ș` or `é`, so its tests read DNC(target). A rerun that itself leaves no readable results does not say which twin ran, so both read its CRASH
  or TIMEOUT. `#sourceLocation` is no limit: `@Test` gives the runner the line in the file itself (checked in the macro's expansion at 6.4.4). CF-2's known-flaky list names a test by its key, so an entry covers every declaration with that key.
- *Findings (#34).* WL-1's links, X3's diagnostics, NZ-1's groups and E46's claims go by the row (`RowIdentity`: the key and the declarations' lines) too. By key, every row with a shared key took the links of the
  first declaration in the file, so a regression could read `no-changed-symbol-referenced`, and a row that held took the group of a failing row with its key. A split partner is a New row on
  the lines of the test D2 linked (`RowLink.targetSpans`, not encoded): another overload with the partner's key is none, matched or New. A row's tie-breaker is decided over both revisions (ID-3) and an inventory's over its own, so links are looked up
  without it, by file and lines. Before, a test that gained a namesake at head lost its base version's links, and one edited with its production change read X1 instead of X1r.
  No test is a helper, a second overload included; a test that another calls is reached by the call (E123).
- *Reruns (#39).* A test waits for EX-9's reruns unless it has a cell itself, by key, file and line (`PlacedTest`): by key alone, a test whose namesake in another file was DNC was left out and read NOT-RUN. CR1's suspects are
  placed in the same way, so two that share a key count as two, and its members are their rows' keys. A run-level finding lists one key per row, so rows that share a key repeat it.
- *Found by* the Linux corpus run (SW-26): IOS-BLE-Library 25, swift-chess-neo 2, 7 and 8; the findings' part by a probe package (#34).
- *Tests.* `TestModuleNamesTests`, `SharedKeyReadingTests`, `TwinDeclarationTests`, `SharedKeyLinkageTests`, `SharedKeyFindingsTests`; `ResultJoinEndToEndTests` (`TD_REVIEW_E2E=1`) runs both kinds through `td-review pr`, and `TestModuleNamesTests` then compares every character with the installed SwiftPM's.

**E123. A test links what the tests it calls reach (WL-1; amends E45 and E119, #40).**
- *The problem.* E45 follows names to helpers, and no test is a helper. So a test that reaches changed code only by calling another test linked nothing, and when it failed the report said
  `no-changed-symbol-referenced`, which points away from the cause.
- *The rule.* A call of a test is followed as a use of a helper is, transitively, from tests and helpers alike. A test stays no helper: a name it shares with something else (`Cart().total`) reaches nothing.
  What counts is a call in the target's own files (a test-support target doesn't see the tests) that Swift's lookup leads to a test: by the name alone, on `self`, `Self` or `super`, or on a type or a value made of it
  on the spot (`Suite().rounds()`). A bare name is looked up in the type the call is written in, with what it inherits, then in the types written around it, then at file scope. The first that declares the name
  decides, a property, an enum case or a type included, but not what another file keeps private. The arguments must fit (`CallLabelMatcher`), an `async` test needs its `await`, and one that is private, or in a private type or extension, is seen in its own file only.
  The called test's attributes are left out, since a call doesn't evaluate them.
- *Where the target doesn't show a type's members*, the lookup ends without a test: in an extension of a type of another module, and in a class whose first inherited type is of another module, which may be its superclass
  (`XCTestCase`, `NSObject` and the standard protocols aside). A production `Cart.total()` called in `extension Cart` is far likelier than a test called there. In a type declared in a function's body only a call on a
  named type is read, and such a type comes before a suite of its name.
- *Limits.* Not linked: a test called on a variable (`let suite = Suite(); suite.rounds()`) or passed as a value, and a suite named through a typealias, its module or a cast. Nor is a file-scope test that a superclass's `private` member of the same file, or an internal member of a test-support type, seems to hide. Linked though not called: the other branch of an
  `#if`, an overload that labels don't tell apart (a static function and an instance test of one name too), a test that a subclass's override replaces for the value at hand, and a file-scope test whose name an outside
  protocol's extension gives the type.
- *Where.* `SwiftCalledTests`, over the calls, functions and other members `SwiftFileReferences` lists; `SwiftLexicalScope` keeps the types a call is written in. A target's types are read only when one of its calls has
  a test's name. The report's linkage line names the tests a test calls.
- *Tests.* `CalledTestLinkageTests`, `CalledTestLookupTests`.

## Packages with a swift-testing of their own (SW-2)

**E124. A test target built with another swift-testing than the toolchain's reads INFRA and is not rerun (SW-2, NO-1, EX-9; amends E4, E5, E17, E18 and
E101).**
- *The problem.* A package can depend on a swift-testing release, and its test targets are then built with that one. Asked for version 6.4, an old release
  writes version 0, which TD-Review does not read (E4). The read failed, the run counted as one without results, and every test was rerun alone (E101, E121). On
  LiveAudioServer #5 (swift-testing 0.99.0) that was 672 rerun processes and about 32 minutes for 112 tests, all UNATTRIBUTED. Nothing had crashed, and a rerun
  writes the same version again.
- *What the releases do,* on Swift 6.4.4 (`Probes/OwnTestingProbe`):

  | swift-testing | asked for 6.4 |
  |---|---|
  | 0.10.0 | writes no stream; the tests run |
  | 0.12.0, 0.99.0, 6.2.4 | writes version 0; the tests run |
  | 6.3.2 | prints `Event stream version 6.4 is experimental.`, writes nothing and runs no test |

- *The rule.* Three things show such a target: records of another version in the stream, that refusal on the console of a run that failed, and a run that succeeded and wrote no
  stream file. Its tests read INFRA. The raw outcome says why, and the arm warns of the count and the reason. They get no rerun (EX-9), no
  repeat (EX-5: INFRA is not behavioural) and no search for joint hangs (E121) when all the tests of the stopped group read so, and they give no CR1.
- *Reruns too.* A first run may not have named the target: after a stop its process may not have started (E111). Its tests then wait in the pool, and the rerun that shows another version, or the refusal, settles them as
  INFRA. A test that a run already gave in version 6.4 is never put down to a refusal. A test that runs alone and only fails would otherwise read CRASH, since its process ends with an error and no result. One that hangs alone reads TIMEOUT, which needs no stream.
- *Whose tests.* A version 0 record that lists a test starts its ID with the module, which is not an underscored field, so only the tests of modules listed there read INFRA. A refusal and a missing
  stream name no module: then it is every test of a module that no readable process listed, but after a stop none, since such a module may not have started.
- *A crash or a hang in such a target* is not looked for, since a rerun's result could not be read either. When a process of another version did not end its run, the reason adds that it died, or that the watchdog
  stopped the run. A process that died while it listed its tests, before another such process, is not seen.
- *Why INFRA.* Either the test ran and TD-Review cannot read what the library wrote, or the library refused to run it (6.3.2). Both are §6.5's environment or tool failure. UNATTRIBUTED says that
  a crash could not be placed and CRASH that one happened, and NOT-RUN gives no reason.
- *Other targets are read as ever.* SwiftPM appends every test process's stream to one file, so records of version 6.4 can stand beside others. A
  test that was running when its process died is still rerun, and so are the tests of a target that wrote nothing when no process wrote version 6.4 and the run failed. Such a
  target died, had not started or was compiled out, and an empty run beside it does not say which. So its tests are no suspects yet: they are rerun together, and in a rerun that succeeds beside records of another version, a target nothing lists reads NOT-RUN. A
  rerun that reads nothing but settles some of its tests leaves the others waiting too. An XCTest target alone adds an empty run at 6.4: beside 6.3.2 the tests then read NOT-RUN before, with no reason. The XCTest
  channel is not touched.
- *Still rerun.* A run that failed without a stream or the refusal, and one with a malformed line, since a crash can cause both (E101).
- *No log on the cells.* NO-2 asks for a bounded log on INFRA. The console belongs to the whole run and would repeat in every row, so the reason stands instead, as for E18's and E119's INFRA.
- *Refused: reading version 0's outcomes.* It is unstable (SW-2), and its issues have neither `isFailure` nor `severity`.
- *Limits.* A target with 0.10 or older beside any target that writes a stream still reads NOT-RUN with no reason: nothing in the run tells it from tests that were compiled out. After a stopped run it is rerun once and reads UNATTRIBUTED. So does, as in any package, a readable target that dies before it lists when a rerun also holds an empty run at 6.4. Alone, such a
  target is still rerun when its run fails, and a test that fails then reads CRASH, since its process ends with an error and no result. After a stop, a run in which nothing was read and only the refusal shows names no target, so each such test may be rerun alone, within E101's budget. With 6.3, TD-Review could ask for version 6.3, which it reads; it does not try. A readable process that dies while it lists its tests, before another readable one, is read as one run with it (E5): the tests it listed read INFRA as never run. Beside a refusal, a
  readable target that listed no test, because its process died first or its tests were compiled out, reads INFRA too. When only some test targets declare the package's swift-testing, SwiftPM 6.4.4 cannot rebuild
  the others once it is built (`unable to resolve module dependency: '_TestingInternals'`, with plain `swift build` too), so both hybrid arms read HARNESS-INCOMPATIBLE. LiveAudioServer #5's ran.
- *Tests.* `OwnTestingLibraryTests`, `OwnTestingEvidenceTests`, `OwnTestingRerunTests` and `UnreadRecordScanTests`, on the probe's captures. Three packages (0.99.0, 6.3.2 and 0.10.0) through `td-review pr` on macOS: one Swift Testing process per arm and none for reruns.

## What the code under test can reach (NFR-9, NFR-13)

NFR-8 to NFR-14 are M5's. These two parts come earlier, since M1's users run TD-Review in their own account. Nothing here is a sandbox: both commits' code still runs
with that account's access to files, the network and other processes.

**E116. A build gets a list of TD-Review's environment, and `td-review pr` warns before it builds (NFR-9, NFR-13; amends E15 and E107).**
- *The problem.* E15 gave a test process a list of variables and a build TD-Review's whole environment. A build runs the manifest, build plugins and macros of both
  commits, so an access token in the shell reached them, and SwiftPM's own sandbox does not hide a variable. Nothing said that the code runs with the user's access.
- *The list.* `SwiftBuildEnvironment` names what `swift build` and `swift package resolve` get, and the `git` commands of EX-10's resolution: what finds the
  toolchain (a test process's variables, `HOME`, `TMPDIR`), the search paths of compilers and `pkg-config`, the cache and settings directories,
  what git and SwiftPM need to reach a host (certificates, git's settings files, proxies), and the language. Any other is unset, `CI` and `GIT_DIR` included.
  Two listed variables lead to credentials and hold none: `SSH_AUTH_SOCK`, the socket of the SSH agent, and `DBUS_SESSION_BUS_ADDRESS`, through which a Linux keyring is
  reached. A private dependency needs them, and code in the same account finds both without being told. Tests also get swiftly's three directories, without which its `swift` finds no
  toolchain from a fresh home.
- *Withheld and named.* A proxy with a user part (`http://user:password@host`), a `GIT_SSH_COMMAND` with `sshpass`, and the variables SwiftPM and git take a login from are not passed. The header names
  each one that is set (`SwiftBuildEnvironment.credentials`). A program that asks for a password (`GIT_ASKPASS`) is withheld without a line, since an editor's terminal sets it for every shell.
- *`--pass-env NAME`* passes one more to builds and tests, and may be repeated. It is an option and not a `.td-review.yml` key: the variable is in the user's shell, so the user
  decides and not the repository. Tests get it too, since `swift test` reads the manifest again: with the variable in the build alone, a manifest that needs it stopped `swift test`, and every test read CRASH. It wins over `pinned`
  (E61); the controls line (EX-11) and the fingerprint (EX-10) then say `NAME=<NAME>`, never the value, so a future cache (EX-15) must not reuse such an arm. `GIT_CONFIG_COUNT` brings the numbered
  keys and values it counts, without which git stops. A name TD-Review sets in every test process (`TZ`, `HOME`) is refused, as in `.td-review.yml`. A name that is not set is a usage error (exit 2) that does not repeat the argument,
  since after `--pass-env $TOKEN` the argument is the token.
- *In the report.* SwiftPM prints the address of a dependency it cannot clone, and a manifest may have put a token in it. So the value of a variable `--pass-env` names reads `<NAME>` in every log, message,
  detail and header line, before NO-2's bound (`Redaction`, `Redactor`). Each character matches as itself, with a backslash, or as `%XX`, since URL encoders differ in what they encode; each line of a longer
  value is blanked too, since a runner's output is read line by line. X3 reads the diagnostics with the value back, since it may be the name of the symbol they miss. A value, or a line of one, shorter than 8
  characters stays: replacing `1` or `debug` would garble the text. A value that the code prints in another form (base64, in pieces) stays too.
- *A build that fails.* When an arm does not build, a warning says that builds do not get every variable and names the option. A manifest that stops itself
  (`Invalid manifest`) now shows the first line of its own message, which often names the variable.
- *The warning.* `td-review pr` writes `LocalRunWarning` to standard error after the commits are resolved and before any of their code runs: both commits' code runs without a sandbox and can
  read and change the user's files. Standard output does not change (NFR-1). `--help` says it too, and RP-1's integrity line says whose access the arms had. So standard error's first line is
  no longer the error: `BuildEntryReader` (E107) takes the first `error:` line, else the first that is no `warning:`.
- *Hooks.* TD-Review's own `git` runs no hook of the repository (`core.hooksPath=/dev/null`). With `core.hooksPath` in the tree, writing a workspace ran the checkout's
  `post-index-change` with TD-Review's whole environment.
- *Limits.* Files are not covered: `~/.netrc`, `~/.ssh` and SwiftPM's registry logins are readable, and a process can read the environment of another of the same user, TD-Review's
  included. Those need the isolation NFR-10 asks for. A manifest that reads a listed variable tests do not get (`PKG_CONFIG_PATH`, `HTTPS_PROXY`) still sees it in the build and not in `swift test`.
- *Tests.* `SwiftBuildEnvironmentTests`, `LocalRunWarningTests`, `CLIExitCodeTests`, `GitExportTests`, `BuildEntryReaderTests`. `BuildEnvironmentEndToEndTests` (`TD_REVIEW_E2E=1`) puts a recording `swift` first on
  `PATH` and reads what each command of a real run got and whether the warning stood before it, and looks for a passed value in a failed build's three formats.

## Labelling the random-sample corpus (VA-7, VA-8)

**E118. People label the corpus by a versioned guide, from blind packets in two phases, and the keys record both
labellers and an adjudicated value (VA-7, VA-8, §13.1; amends E107).**
- *The problem.* VA-7 needs each drawn PR's type "labelled independently of the matrix (by the blind labellers)",
  and VA-8 needs each own commit marked structure, behaviour or tangled "from its diff alone (message hidden)". The
  PRD names three PR types and no others, defines no adjudication procedure for either (SM-4 and SM-1 name
  adjudication; SM-4's agreement reporting is the model here), and says nothing about who may label. E107's run sheet
  had two free-text type columns and `notes`, and no file held commit marks.
- *Two documents.* `docs/corpus/labelling-guide.md` is the labellers' and the adjudicator's, handed out as a single
  file that links nothing in this repository, since the repository holds TD-Review's output about the drawn PRs.
  `docs/corpus/labelling-coordinator.md` is the coordinator's: roles, blindness, the pilot, the commands and how the
  keys are read. The guide is versioned (v0.1 for the pilot, then v1.0, fixed for the main round) and binding for the
  keys; its revisions are decided by the labellers and the adjudicator, not by the coordinator, who may be a TD-Review
  author.
- *PR types* are a closed list: `bug-fix`, `feature`, `behaviour-change`, `refactor`, `tests`, `maintenance`, `docs`,
  `unclear`. Any change to what production code does decides among the first three, so VA-7's denominator never
  loses a PR with a behaviour change. Production edits made only to keep the code building are `maintenance`, and a
  language-mode migration's annotations are too unless a caller-facing capability is its purpose. VA-7's primary
  share reads the PRD literally, over `bug-fix` and `behaviour-change` (CM-10 and §6.8 keep features apart);
  `feature` is reported beside it, alone and merged in.
- *Commit marks* add `unclear` to VA-8's three, counted with `tangled`, as CM-3 counts Unlabelled with Mixed. Part B
  follows §6.8: tests that say something new and build inputs that change what runs are behaviour, CI, diagnostics-
  only settings, examples and moves among non-public access levels are structure, and the guide sets the four cases
  where that differs from part A side by side. Neighbouring diffs of the same PR may be read: "from its diff alone"
  is read as excluding metadata, not context. A PR is curated when every own commit has an adjudicated mark and at
  most k (CM-3's, illustratively 1) are `tangled` or `unclear`; VA-8's figure is curated ÷ PRs with at least 2
  buildable commits.
- *Who.* Two labellers and an adjudicator who are not TD-Review's authors and have not seen TD-Review's output for the draw.
  §13.1 says this of adjudicators, and the guide extends it to labellers. No AI assistant labels. A TD-Review author may
  coordinate and wrote the worked examples, which come from the M0 real-repository run; `packets.py` leaves those
  PRs out. The pilot's people do not label the pilot's PRs in the main round (`packets.py --exclude`); where no one else
  can, `merge.py --exposed` marks them `pilot-exposed` and figures are given with and without them (`summarize.py`
  prints VA-8's both ways).
- *Blind packets.* `Probes/Labelling/packets.py` reads git objects only, so it runs on the host. Per commit it writes
  the diff against the first parent (renames found at 30 % similarity, the clone's attributes ignored) with git's
  `index` lines removed: no message, author, date or ids, though file contents may still name them, which the guide
  says is no evidence. Phase 1 is the commit-marks form and the diffs; the PR-type form, whose links show the
  messages, is handed out only once a labeller's marks are back, and the adjudicator decides the marks first, from
  the diffs. Packet names are `p` and 9 hex digits of a salted hash, so a spreadsheet keeps them as text. Every PR
  with at least 2 own commits gets a packet (`--commits all`), so which PRs have one says nothing about TD-Review's
  builds. Merge steps `history.py` did not see as base advances are printed for the coordinator, who leaves out
  CM-4's with `--base-advance`; a PR with a fixup is refused, as CM-5's folding is not implemented, and a revert is
  marked by its own diff, unpaired.
- *Keys.* The run sheet gains `va7_pr_type_adjudicated`, before `notes`. `RunSheet.keyColumns` has four columns, and
  a sheet without one is refused as before: tuning-1's sheet, whose keys were all empty, was regenerated. The value is
  the agreed type or the adjudicator's decision. `notes` starts with the guide version and the labellers. Commit marks
  go to `docs/corpus/labelling/<draw>/commit-marks.tsv`: `pr`, `k` (its history step), `sha`, both labellers' marks,
  the adjudicated mark, `notes`, `guide_version` and `labellers`. `merge.py` writes both, never under a pilot
  version, and keeps the adjudicator's decisions across runs. It prints raw agreement, Cohen's κ with a 95 %
  bootstrap interval over PRs, the confusion tables and the minutes, for the types, for VA-7's grouping, for the
  marks and for each labeller's curated verdicts. With `--marks`, `summarize.py` fills `record.tsv`'s `curated`
  (refusing pilot-version marks); without it, the probe's outputs are byte-identical to before.
- *The pilot.* `Probes/Labelling/pilot.py` picks 10 PRs of a draw by a SHA-256 walk with its own purpose: cells by
  test change, buildability and commit count, quotas, one PR per repository, and no PR with more than 10 own commits.
  It lists the same walk's next two PRs per cell as replacements. The committed `pilot.tsv` holds no cell: those are
  TD-Review output and go to standard error. Pilot labels are never data.
- *Order.* The keys are committed before any §7.7 rule is scored on the draw (VA-7). An evaluation draw's keys come
  before `--open` (E107). SM-14 reuses part B with decoy commits; its mapping of the marks to "behaviour-preserving"
  and how decoys are shown are fixed before its draw opens.
- *Tests.* The scripts are probes. Their mechanics were checked on the pilot's real packets and on dummy forms,
  never as data, against a copy of the corpus. `RunSheetTests`, `BuildRecorderTests` and `ScreenDrawTests` cover the
  fourth key column.

## Large groups stopped by the watchdog (#38)

### Decisions

**E120. A stopped run's running tests are halved when the budget cannot run each alone, until two parts hang (EX-9,
SW-20, NFR-1, FI-9; amends E101; amended by E121).**
- *The problem.* E101 ran a stopped run's suspects alone and never halved them. Of N suspects past 99, N - 99 read
  UNATTRIBUTED wherever the culprit sorted, and the culprit too when it sorted last. It takes more than 99 tests that
  have started and cannot end: a test that blocks the main actor holds every `@MainActor` test of its process.
- *Measured.* A probe package of 150 `@MainActor` tests and a free test that blocks the main thread at head only (tier 1,
  a 5 s watchdog, a busy machine): 52 tests read UNATTRIBUTED, the hang among them (Indeterminate), after 100 rerun
  processes in 352 s. With E120 the hang reads TIMEOUT (U2), the other 150 pass, and 78 processes take 230 s.
- *The rule.* A stopped run with a reading leaves a halvable group (`AttributionGroup.hung`, E121), halved only when it
  has more tests than the budget left can run alone, never for having more than 8: a half that hangs costs the
  watchdog's time again (about 150 s at the default). With the whole budget, up to 99 suspects run as before, and one
  hang among 100 to 194 costs one more stop. When both halves hang, halving narrows nothing, and their tests run alone
  in key order.
- *A budget nearly spent.* Only an alone run gives TIMEOUT, so a stopped group is halved only when halving, at two
  processes a level, reaches a part whose tests can still run alone (`AttributionState.shouldHalve(_:)`). Else they run
  alone in key order, as before: with 5 processes left and 8 tests running, halving ended with 2 tests never run alone,
  the hang among them, where E101 found a hang that sorted among the first 4.
- *Several hangs.* Halving to the end was tried in the simulator and refused: 20 hangs among 200 tests left 119
  UNATTRIBUTED, against 101 without halving, at about three times the time. Stopping at the first level where both
  halves hang costs two processes and two stops there: 103 UNATTRIBUTED.
- *A hang no half shows.* The halves' outcomes stand, as a crashed group's do. CR1 is for crashes, so a warning
  says it: `<n> tests were running when the watchdog stopped a test process, and none was left running when they were
  rerun in two groups: what stopped it is not attributed`.
- *What it does not change.* A blind run is never halved (amended by E121). XCTest runs one process per test. A test that finishes alone
  and stops every group (#18) still leaves the tests that share its last group UNATTRIBUTED.
- *Tests.* `CrashAttributionStopTests`: one hang at three positions among 150, one among 400, 99 suspects never
  halved, budgets too small and just large enough to narrow, a hang in each half, and a hang no half shows.

**E121. After a stopped run, or one with no results, reruns go on past the budget while few of them are stopped; a
run with no results is halved like a stopped one; tests that hang only together are looked for and read UNATTRIBUTED
(EX-9, SW-20, NFR-1, FI-9; amends E101, E111, E112 and E120).**
- *The problem.* E120 left three hangs unattributed (#48). With hangs in both halves of more than 99 running tests, the
  budget ends before the last tests run alone. A run with no results was never halved, so past 99 tests it read
  UNATTRIBUTED wherever the hang sorted, and XCTest's tests past its 100 reruns were not rerun at all. When no half
  hung, every row passed and only a warning said that the arm had been stopped.
- *What a rerun costs.* A test that finishes alone costs a second or two; one that hangs costs the watchdog's time, 120
  s by default. A limit on processes alone treats them the same. So the budget of 100 stays, and what it leaves gets
  overtime with two limits.
- *Overtime* (`RerunOvertime`): at most 300 more processes (`ArmSettings.overtimeProcessLimit`), ending once the
  watchdog has stopped 10 of them (`overtimeStopLimit`). One more stop is possible, of the last together run, so at
  most about 22 minutes of stops at the default. It opens only when the budget is spent and a run was stopped or wrote
  no results. An alone rerun that hangs counts as stopped. A run that only crashes keeps E101's limit. One allowance
  serves all batches and both channels of a `run(selection:preassigned:)` call. EX-5 repeats a TIMEOUT that differs
  from the other arm's cell as any other cell, outside this limit: two more alone runs each by default.
- *Swift Testing in overtime.* The suspects left run together first: the hangs found so far are not among them, so one
  process often settles them all. What still hangs is narrowed by E101's and E120's rules. Tests of a together run
  that got no process (`AttributionState.notRun`) go back to the pool. After the last stop one process is kept, so
  tests that finished alone still get their outcome (E17). A later batch that begins with fewer than 2 processes left
  starts in overtime.
- *A run with no results* is halved under E120's rule: only past the budget, only when that can reach a part that can
  run alone, and no further once both halves write none. When tests that all finished alone write no results together,
  they are halved again, in overtime when the budget is spent, so that mostly only the test that keeps the results
  from being written is left without an outcome. Its warning when both halves write results and the watchdog had not
  stopped it is `<n> tests of a run that wrote no results were rerun in two groups, and both wrote results: why the
  first run wrote none is not known`. CR1 is still not evaluated for it.
- *XCTest* (`XCTestOverflow`): the first 100 tests run alone as before. The rest run in `--parallel` runs, where each
  test has its own process, so an outcome is as good as one from an alone rerun; a failure the console does not
  explain, which on Linux a namesake's output can cause (E112), is rerun alone. A hung test keeps one of SwiftPM's
  workers, so when as many hang as there are workers, the tests behind them never start: what is left is then cut in
  eighths, of no fewer tests than there are workers, until the tests of each part can all start. Then what is left
  runs alone while overtime lasts. A test that a run which ended normally did not list (one compiled out, say) is not
  rerun, and the warning counts it.
- *Tests that hang only together.* When both halves of a stopped group end, and every test has its outcome, the group is
  rerun whole, with the tests of its modules that had ended in the stopped process: a test can leave behind what stops
  the others, and end long before the watchdog fires. If that ends, the warning says the hang did not come back. If it
  hangs, TD-Review looks for the shortest prefix that still hangs: its last test belongs to the set. It keeps that test,
  looks again, and stops when the tests it kept hang by themselves. A prefix grows by an eighth of what is left, from
  the side that ends, so each round costs one stop: a pair takes at most 9 stops up to 1,000 running tests, the
  group's own included, and 10 beside ended ones. The overtime pays for these reruns, those of all groups together, so
  the budget a later batch shares is untouched. A probe that ends costs the time its tests take, so those may rerun at
  most 30 times the tests searched; a pair needs about 7 times on average among 400 tests.
- *What the tests found read.* UNATTRIBUTED where only a rerun had passed, as EX-9 says of a hang no test shows alone:
  passing beside other tests does not say what they do together. A test that had ended before the stop keeps its
  outcome. So their rows are Indeterminate rather than passing. A failure stands. The warning names them. The other
  tests keep their outcomes. When the search ends without such a set, as it can for three or more tests of a large
  group, or for a pair beside about 1,000 tests that had ended, every outcome stands and the warning says they were
  not found.
- *Refused: halving on after both halves hang.* Each level costs two stops; 53 quick tests alone cost less than one.
- *What it does not change.* Two tests that hang only together among at most 99 running tests, or in one part small
  enough to run each of its tests alone, still leave that part UNATTRIBUTED (#18's shape), or, when one of them had
  ended before the stop, let every test pass with no warning: looking for them there would add stops to every run with
  a slow test near the watchdog's limit. More suspects than budget and overtime can run alone, or more than about 10
  hangs past the budget, are still left UNATTRIBUTED in part, with a warning.
- *A test that keeps results from being written, beside a hang,* can still take others with it. When a run holds both
  and is stopped, nothing shows which of its tests were running, so those that had finished alone are set aside: 120
  tests with two hangs and one such test left 67 UNATTRIBUTED in the simulator, against 21 before this decision.
  Returning them to the pool instead was tried there: it helped 58 random cases and hurt 88. And when overtime goes on
  running nearly as many tests alone as it has processes, none is left to halve them (394 tests: 297 UNATTRIBUTED,
  against 295 before).
- *Warnings.* The limit reads `limit 100 rerun processes, and <n> more after a run that was stopped or wrote no results`
  when overtime ran. XCTest's reads `<n> XCTest tests left without an outcome got none from EX-9's reruns (<limit>):
  UNATTRIBUTED`. Warnings of XCTest's reruns together are kept, as `rerun: <warning>`.
- *Measured.* Three packages through `td-review pr --tier 1` with an 8 s watchdog, R11 before and after this decision. 150
  quick main-actor tests and a hang sorting before and after them: 54 of the quick tests UNATTRIBUTED before, none
  after, and both hangs TIMEOUT in each. 152 tests, of which one hangs only once another has begun: all PASS and an
  unspecific warning before; after, the one that hangs UNATTRIBUTED and the warning naming both. 20 hanging XCTest
  tests and 400 quick ones on 18 cores: 98 of the quick tests UNATTRIBUTED before, none after. Three quick tests over
  the first and third package read FLAKY(1/3) after: other work loaded the machine, and the short watchdog stopped
  each once while it ran alone. For the same reason the runs' times, 672, 172 and 2,678 s before and 1,959, 495 and
  3,139 s after, do not measure what the reruns cost.
- *Tests.* `CrashAttributionOvertimeTests`, `CrashAttributionJointHangTests` and `XCTestOverflowTests` in the simulator;
  `HungGroupEndToEndTests` (`TD_REVIEW_E2E=1`) through the pipeline.
- *Question for the PRD.* CR1 is for crashes. Should a hang that needs several tests have a run-level finding too?

**E125. The headline names the shared test code and test data that changed (RP-2, RP-3, RP-4, CL-2, WL-1; amends E48, E49 and E56, #81).**
- *The problem.* A pull request can weaken a helper, a mock or a trait that many tests share while every test still
  passes. Each test then reads U1 Held, neutral, and neutral rows are folded away. So the report named the changed file
  nowhere, not even with `--all`; only the JSON had it, per test. RK-10's list has no rule for this move: S3 catches it
  only when the bug comes in the same pull request and the tests still pass.
- *The line.* After the level counts, `Test support changed: Helpers.swift (6 tests may use it)`, in the terminal and,
  outside every folded part, in the comment. Files the pull request adds or deletes follow as `added:` and `removed:`,
  since a new file more often adds to the tests than weakens them. A helper that moved and changed on the way is in one
  file added and in another changed or removed. Each kind names three files and counts the rest: code before data, so
  that a few fixtures never hide a helper, then most tests first. Every row's `support_causes` in the JSON has them all,
  so the schema doesn't change.
- *What it is.* A fact, not a finding: no rule, level or count changes, and it doesn't say that the file is weaker.
- *Which files.* Those behind the `helper` and `resource` causes, and since E146 `imports` (CL-2), of the tests present
  at both revisions. "May use" is CL-2's over-approximation: a changed file marks every test of its target, also when what changed in it is
  `private`, and `--support-scope callgraph` narrows the count as it narrows the rows. Not named: `Package.swift`, which
  is no test code and would mark every test in each pull request that updates a dependency; a test's own traits, which
  nothing shares; and what a moved test merely reaches now, where no support changed (#42; `isSupportReachedByMove`, never
  encoded). A suite's folded assertion helper (E106) is no support, and M2 judges it.
- *Places.* A finding by an S-rule is about the support change, so its place to look names the support files, at most
  three and before the hunk, where it read `+1 more`. `Package.swift` is named there when it is the cause.
- *Names.* The headline, the table and the hunk view shorten paths against one list (`ShortPath.all`), so a file has one
  name in a report. A data file can have any name. In the terminal a support file is quoted as D22 says, so a line break
  in its name can't forge a line of the headline; in the comment it is a code span (NFR-14).
- *Refused, for now.* Judging whether a helper outside a suite got looser (#54 has that question), and raising a bug that
  the new shared code turns into a skip or a known issue to S3's level: that changes §6.7's rule on declared outcomes.
- *Tests.* `SupportFileChangeTests`, `MovedTestReachTests`; `Specs/Features/rules/shared_test_code.feature`,
  `Specs/Features/report/red_at_head.feature`.
- *Question for the PRD.* RP-2 has no headline item for this line; it sits between items 4 and 5.

**E126. The headline names the tests that fail on the new code (RP-2, RP-4, FI-10; amends E49, E56 and E125, #66).**
- *The problem.* FI-10's k counts what the code changed. A test that new test data or a changed helper broke (R10 P,
  R11 R) isn't in it, and its finding, S2, is a note. So "0 of 2 tests change outcome" and "Suspicious or above: none."
  could stand above a test that `swift test` fails.
- *The line.* After the level counts and before E125's line, which often names the cause: `2 tests fail on the new code:
  LedgerTests/priceList() · 1 failed on the old code too`, in the terminal and, outside every folded part, in the
  comment. It counts every test that fails at head, and names at most three that didn't fail at the base, in the
  table's order. Those that did are only counted, since U4 is neutral and the pull request didn't cause it.
- *What it is.* A fact, not a finding: no rule, level or count changes, and the JSON's schema stays, as every cell is
  there, but for a silenced test's (below). It says what the tests did at each commit. So it also counts a regression
  (U2) or a red new test (N4) that the next lines name again, a test on the known-flaky list (#75), one whose known
  issue no longer happens (#72), and what a broken base (B1) leaves unjudged.
- *Which cells.* R11 and R00, by their full run where a selection run judges the row (EX-6), as B1 reads them. FAIL,
  ERROR, CRASH and TIMEOUT count, and XPASS: a cell reads so only when the runner failed the test for a known issue that
  didn't happen. FLAKY doesn't, since the test passed too, and neither do results that say nothing about the test, such
  as SKIPPED, DNC and INFRA. A silenced test has no R11 cell (§6.6), but `withKnownIssue`, a condition or an active `#if`
  can let it run and fail, so the line reads it from R11's own run.
- *Where `swift test` can differ.* It has no watchdog (SW-20), so a test that TD-Review stopped as hung might pass there after
  a long wait. And the line doesn't count a failing XCTest result that TD-Review can't match to a declaration, which no part
  of the report shows (#33).
- *No line when none fails.* FI-9: that TD-Review saw no failure doesn't mean that every test ran.
- *C2 stays as it is.* It says that a test-only change moved outcomes and not which; the new line names the test when it
  now fails, and the table when it now passes (S1).
- *Refused.* Splitting S2, so that a test which its support breaks is suspicious, as an edited one is (M9). S2's harmless
  reading, a planned fixture migration, holds for the level; what was missing is that a test fails.
- *Tests.* `HeadFailuresTests`, `LedgerGoldenTests`; `Specs/Features/report/red_at_head.feature`,
  `Specs/Features/rules/known_issues.feature`, `Specs/Features/rules/known_flaky.feature`.
- *Question for the PRD.* RP-2 has no headline item for this line either; it comes first of the two between items 4 and
  5. Appendix A.1 and A.2 don't show it.

**E127. A known issue that happens reads as a pass (§6.5, §7.7, FI-10, TQ-1; amends E20, E32, E34, E35, E36, E39, E40, E41, E42, E46, E47, E49, E52 and D12, #72).**
- *The problem.* XFAIL is a declared outcome, and only N5 named it. So a regression in a test that also has a known
  issue was Indeterminate and not in k, and every unedited test with one was Indeterminate on every pull request (91 of
  143 such rows in 16 real ones). A new test that fails on old code and reaches its known issue at head read "Born
  silenced. It asserts nothing at head", which isn't true.
- *The rule.* XFAIL says that the test passed: whatever is outside the known issue held. So it matches `P` and `any`
  where no cell the row reads is PASS or XPASS, and is a mismatch, not a stop, for what it doesn't match. The rules are
  the same for every class: U2, U3, U6 and U8, the S-, M- and X-rules. A row that also passes without its known issue
  says two things about it, so there XFAIL stops a rule as before: XFAIL → PASS (a known issue marked intermittent),
  PASS → XFAIL, and XPASS → XFAIL on an unedited test.
- *Five rules don't take it,* because another judges the row. U1: U10, neutral and not held, as U9 is for skips. N1: N6,
  `verify`. N1i and N2: N7. N7's own `P`: N3. `RuleTableValidator.withoutKnownIssues` lists them.
- *New tests.* The old code decides. R@A → XFAIL is N6: a check failed there and holds at head, so it counts in k, is in
  TQ-1's discriminate bucket and claims its hunks, as M10 does. It is `verify` and not `expected`, since a known issue
  ships with it. XFAIL → XFAIL is N3, a note, raised like any N3. P, R (not @A)
  and D on the old code are N7, suspicious as before with a true reason. XPASS → XFAIL has to be: a pull request that
  files its own bug away gives the same cells as an honest test of a repaired helper. D → XFAIL and R (not @A) → XFAIL keep the level they had. N5 is left with SKIPPED.
- *A known issue not seen on the old code.* A pull request can put its own bug into a `withKnownIssue` that is already
  there, beside the old one: the cells stay XFAIL, and no marker is added. R01 and R11 run one test text, so
  `MatrixRow.hasNewKnownIssue` compares where their known issues happened, by file, line and column (`KnownIssueRecord`,
  kept on red and XFAIL cells). It is true if R11 has a place that R01 lacks, or if the runner said in a red R01 that the
  known issue wasn't recorded. Every file of a test target counts, a shared helper's too, as both arms run the same ones.
  Production code doesn't: a helper there can record an issue on a line that moves between the two.
  - *XFAIL → XFAIL* is then N7, not N3.
  - *An edited or support-affected test* gets no verdict milder than `verify`: M1, M2s, M5, M7 and M11 stop, and
    `RowJudge` holds back a rule that doesn't read R11, as U10 on a support-affected test. The row is Indeterminate, as
    before this decision, and names the cell. A suspicious rule keeps its verdict.
  - *N6 stays `verify`,* and so does M3; any finding but N7 that takes such a cell adds `a known issue not seen on the
    old code`. The five honest tests of SwiftIdempotency's pull request 25 give the same facts: the old helper reported
    nothing.
  - *It replaces no dropped test.* Such a test still claims its hunks, so N3 isn't raised beside honest evidence, but a
    dropped test that fails on the new code stays X1 and isn't X1r, also where the two are halves of a split (D2).
  - *No known issue seen is not "the same".* An R01 that failed before it got there, one whose intermittent known issue
    didn't happen, and a test that doesn't compile with the old code (D) show none. So an honest old bug can count as
    new there, and an edited test that calls new API and has a known issue is Indeterminate, not M11. That errs on the
    side of a look, and it is why the texts say `not seen` and not that the old code doesn't have it.
- *A check moved into a known issue is `looser` (D12).* It read as structural, so M1 would have folded it away.
- *Where N5's level is lost.* N5 judged a known issue from R11 alone. N6, N7 and N3 need R01, so such a test is now
  Indeterminate at tier 0, and at any tier where no rule can read R01 (SKIPPED, DNC(collateral), FLAKY,
  HARNESS-INCOMPATIBLE), as a new test that passes is.
- *Outside the table.* What compares cells does the same (`MatrixRow.comparedSymbol`): k, the cells to run again (EX-5),
  CL-8 and C2. A repeat that reaches the known issue where the first run failed makes the cell FLAKY; it was ignored
  before. So does one in which the issue doesn't happen (XPASS) beside one in which it does: the runner fails the first
  and passes the second. EX-13 counts such a test among those that ran, so a few red tests beside many with known issues
  are no longer a broken base. EX-6 tells XFAIL from SKIPPED.
- *U7 stays a note,* since the fix is usually welcome. Its reason now says that the test fails, and where the test at head
  reads XPASS the finding adds `the test fails now: remove its withKnownIssue`. E126's line names the test.
- *Capabilities.* U10, N6 and N7 need `reports_expected_failure`; without it XFAIL never reads as a pass.
- *What it can hide.* A known issue that now fails in another way at the same place: messages aren't compared. And on
  an unedited test, U10 can't see a check inside the known issue that fails only now, since R00 and R11 can be different
  texts of the file. `swift test` passes there too. Nor does any rule compare known issues that are recorded in
  production code, such as a library of test helpers in `Sources`.
- *Schema.* 1.7: the new rule IDs.
- *Refused.* Reading XFAIL as `P` everywhere: PASS → XFAIL would then be held, which is how shared code can hide a bug
  (#81). Only correcting N5's words, which leaves the regression unseen.
- *Tests.* `KnownIssueRuleCases`, `KnownIssueComparisonTests`, `NewKnownIssueTests`, `KnownIssueRecordTests`;
  `Specs/Features/rules/known_issues.feature`; the planted `u-known-issue-regression`, `n6-known-issue-evidence` and `n7-known-issue-at-head`.
- *Question for the PRD.* A new test of a new helper, D → XFAIL, is suspicious even if it only checks that the helper
  reports a failure. Should it be uninformative, like N2? Then a new function that ships with a known bug would be too.

**E128. The report says what the known-flaky list hides (CF-2, RP-2, RP-4; amends E49, E56, E57, E60 and E126, #75).**
- *The problem.* A pull request could put a test that passes every time on the list, and the report said only that
  `.td-review.yml` changes. From then on a regression in that test, however steady, was a note, and "0 of n tests change
  outcome" stood above it. E126's line names the test, but not that the list is why it isn't counted.
- *When the pull request changes the list.* A warning names the tests it puts on it, and another those it takes off,
  each with what it did on the old code and on the new: `LedgerTests/totals() (PASS → PASS)`. A new test is read in R01
  and R11, a dropped or silenced one in R00 and R10, every other in R00 and R11. A test that does something else in the
  full run (EX-6) says so, as in the table, and so do a deleted test and a name for which TD-Review finds no test. `td-review
  classify` and `td-review config` run no test, so they give no results.
- *Whose change.* The pull request's own: from the commit it branched off to its head, without what the base already
  has. With `--base main` E57's warning also comes when only main changed the file (#54), but these don't. When git
  finds no common commit (a shallow clone) or several with different lists (each branch was merged into the other), or
  the list the pull request started from can't be read, TD-Review compares with the base's list and says so. A renamed test
  that is listed by its old name is on the list already (E60), so its new name isn't named; `td-review config` reads no
  tests and names both.
- *What a person reads.* The terminal and the comment name ten and count the rest; the JSON of `pr` and `classify`
  names all. Names that no test has come last, so that they can't push a test out of the ten. A name is cut after 200
  characters, and is in quotes when it holds a space, a comma or an arrow, so it can't read as another test with a
  result (NFR-14).
- *A file TD-Review can't use.* If the pull request's `.td-review.yml` has a mistake, a warning says so, with the line, and
  that TD-Review stops at the file once it is merged as it is. It says the second only if the base still has the file the
  pull request started from: else git merges the two, and the mistake may not survive. That answers a question of #54.
  A variable that `pinned` may not set (E61) isn't checked here.
- *A file TD-Review doesn't read.* Before, only a merged file was parsed. The pull request's can be made to cost the parser
  minutes, by aliases that name aliases, or by keys that hold keys, 500 deep, since Yams hashes each with all that is
  inside it. So TD-Review leaves a file unread, and says why, if it is larger than 64 KiB, may use an anchor, or has more
  than 100 of `[`, `{` and `? ` (`PullRequestConfig`). It counts them in the bytes, comments and quotes included: that
  can refuse a file that is harmless, but no file gets past it. The line of a repeated key is searched for five times,
  not a hundred. The base's file and `--config`'s have no such limits.
- *When a listed test breaks.* After E126's line: `1 test on the known-flaky list would otherwise be suspicious or
  above: LedgerTests/totals() (U2 Regression) · passing or failing alike in all 3 runs`, in the terminal and, outside
  every folded part, in the comment. It is about the demoted finding, so it also covers a red new test (N4), a deleted
  one (X1) and what an edit weakens; a fix (U3) or a demonstration (N1) isn't in it. It names three, the most serious
  level first.
- *Alike in all runs.* Said only when each cell behind the finding was run again (EX-5) and every run gave a pass, or
  every run a failure, of whatever kind. One run that was skipped or gave no result, and nothing is said. A cell whose
  runs differ is FLAKY. That makes the row Indeterminate, or, where the finding doesn't read the cell (M9 reads R11
  alone), leaves the steadiness out.
- *What it is.* A fact, not a finding: no rule, level or count changes, and the JSON's schema stays, as the row has
  both findings.
- *Refused, for now.* Leaving the finding at its own level when every run agrees. CF-2 says that a listed test's
  transition is a note, and a test can fail for a lasting reason that isn't the pull request's, such as a service that
  is down. #75 has that as a third option.
- *Tests.* `KnownFlakyChangeTests`, `KnownFlakyChangeSourceTests`, `KnownFlakyRendererTests`, `ConfigLoaderTests`,
  `KnownFlakyListEndToEndTests` (`TD_REVIEW_E2E=1`); `Specs/Features/rules/known_flaky.feature`,
  `Specs/Features/config/which_file.feature`.
- *Question for the PRD.* RP-2 has no headline item for this line either; it comes between E126's and E125's.

**E129. A changed comment is no production change, and the headline names removed tests (CL-7, X2, C2, C3, RP-2; amends E47, E49, E56 and E126, #86).**
- *The problem.* X2 is suspicious in a test-only pull request, since "a removal in a test-only PR is how a later
  behaviour change gets laundered". Test-only was read from the classes of the changed paths, so one changed comment in
  the sources made the same removal a note, folded away in the comment under "Suspicious or above: none."
- *Same code.* A modified Swift production file no longer counts as a production change when its tokens are the same at
  both commits (`SwiftCode`). Then X2 is suspicious, C3 fires, and so does C2 if an outcome moved. C3 and X2 say `only
  comments or spacing change in 1 production file`.
- *Why tokens, not lines.* E87 asks which changed lines hold code. That misses a comment at the end of a line of code,
  and would need its rule for `/*` and `*/` around unchanged lines. Between two tokens it counts whether there is
  nothing, a space or a line break, since Swift reads `a -b` and `a - b`, or `return` and a line break, differently. A
  comment is a space, or a line break if it holds one. After an opening bracket, before a closing one and around `,`
  and `;` it can't matter, so there it doesn't count. A string literal is compared byte for byte.
- *What still counts as a change.* An added or deleted file, a file that isn't Swift, the manifest (its first comment
  sets the tools version) and every file TD-Review can't place (E47). So do a Swift file that a target ships as a
  resource, one with a syntax error on either side and one that isn't UTF-8, and everything when the linkage wasn't
  built.
- *Comments alone.* A pull request that changes comments in the sources and nothing else isn't test-only: C2 and C3 ask
  for one changed path beside those files.
- *What it can get wrong.* A comment can matter: to a macro or a build plugin that reads it, to `#line`, and to a test
  that reads the sources. This only ever raises a level: the tests run as before, and an outcome that such a comment
  moves is reported by C2.
- *What it misses.* A source file that is also reached through a linked directory has a second changed path, which TD-Review
  can't place, so the pull request isn't test-only. And where the manifest isn't static, TD-Review doesn't know the
  resources, so a changed comment in a Swift file among them doesn't count as a change.
- *The hunks stay.* A changed comment is still in the hunk view, linked to no test (E87, #74).
- *The line.* After E128's: `1 test deleted or silenced: LedgerTests/totals() (silenced, X2 Redundant removal)`, in the
  terminal and, outside every folded part, in the comment. It has every dropped or silenced test, at any level, and
  names three, in the table's order. "guarantees removed" still counts them by rule. An Indeterminate one is named
  without the reason, which the table has.
- *What it is.* A fact, as E126's line is: no rule changes, and the JSON's schema stays, as every row has its class.
- *Left open, and settled in E141.* Whether switching off a test that passes should always be suspicious.
- *Tests.* `SwiftCodeTests`, `SameCodeFilesTests`, `RemovedTestsTests`, `RemovedTestsEndToEndTests` (`TD_REVIEW_E2E=1`);
  `Specs/Features/rules/dropped_and_silenced.feature`.
- *Question for the PRD.* RP-2 has no headline item for this line either; it comes between E128's and E125's.

**E130. A `test*` method that XCTest doesn't run is no test (SW-12, D6, CL-5; amends D6 and D21, #95).**
- *The problem.* TD-Review took every instance method of a test class that is named `test*` and has no parameters for a
  test. XCTest finds methods through the Objective-C runtime, and a `private` one isn't there. So a pull request that
  made a test `private` switched it off, and its row said `unchanged`, Indeterminate, `R11 NOT-RUN`, with no X1 or X2.
- *What XCTest runs*, measured on Swift 6.4.4 and macOS (`XCTestDiscovery`). Not a method that is
  - `private` or `fileprivate`, by its own modifier or by that of its extension, unless it or the extension is
    `@objc`, or it overrides another;
  - `@nonobjc`, by itself or by its extension, or `@objc(name)` with a name that doesn't start with `test`;
  - one that returns something, even with `@objc`, or that throws one type of error.

  `Void` in any spelling and `throws(any Error)` do run, also through typealiases of the target, and so does `Never`
  without `throws` or `async`. A test in a `private` class runs too.
- *Then.* Such a method is an undiscovered candidate (D6), like one renamed to `xtestTotal`. A test that becomes one is
  Silenced (`no-longer-discoverable`), so X1 and X2 judge it and E129's line names it. One that XCTest starts to run is
  New, and one it runs at neither commit has no row any more. It is a helper, so a change in it makes the target's
  tests Support-affected (D9). A subclass that inherited the test has it as Dropped, as when it is renamed.
- *A name is less.* Such a helper's name is no evidence for a deleted test whose name it only continues:
  `testLoadFixture` beside a deleted `testLoad`.
- *Kept.* What makes a class with a superclass from elsewhere an XCTest class (D21) is still the method's name and
  parameters alone.
- *What it can get wrong.* A `private` method that meets an `@objc` protocol's requirement runs, and one that returns
  another module's alias of `Void` does too; both read as no test. A `fileprivate` override of a `fileprivate` method,
  and a method in an extension of a generic class, don't run and still read as tests. On Linux, where XCTest finds its
  tests in another way, nothing was measured. A test that became a private step of another test still runs, but reads
  Silenced, like one whose step has another name; its finding then names that test (E142). An assertion helper that such a method calls is no longer
  folded (E106), so a weakened check in it is a line under "Test support changed" and no M2 for the tests that call it
  too.
- *Tests.* `XCTestDiscoveryTests`, which with `TD_REVIEW_E2E=1` compares the rule with the installed XCTest's own list;
  `Specs/Features/classification/silencing.feature`.

**E131. A changed README, CHANGELOG or LICENSE is no production change (X2, C2, C3; amends E47, #86).**
- *The problem.* E47 counts a path that TD-Review can't place as a possible production change. So one line in the README
  made a test that was switched off a note instead of suspicious, like the changed comment of E129.
- *Which files.* `README`, `CHANGELOG` and `LICENSE` at the package root, in any letter case and with any extension
  but `.swift`, if no target holds them. Such a file describes the package. How often tests read one wasn't measured.
  Whether it is added, edited or deleted makes no difference. Such files alone, or beside production files that keep
  their code, are not test-only.
- *What still counts.* Every other path TD-Review can't place, such as `docs/rules.md` or a `.feature` file: tests do read
  those (#79).
- *It says so.* C3 and X2 carry `a change to README isn't counted`, in TD-Review's words and not the file's own name,
  which could mention someone in the comment (NFR-14), since a test can read it, as this repository's own do. If the
  edit moves such a test, C2 blames the tests for it. A finding on a removed test only ever rises.
- *Refused.* Asking first whether a Swift file names it. A manifest's `exclude: ["README.md"]` would match, and a test
  that reads every `.md` file would not.
- *Tests.* `ProductionDiffTests`; `Specs/Features/rules/whole_run.feature`,
  `Specs/Features/rules/dropped_and_silenced.feature`.

**E132. A closed terminal ends a run like Control-C (NFR-7; amends E13, E16 and E103, #67).**
- *The problem.* Closing the terminal's window sends SIGHUP, which TD-Review didn't handle. It ended at once; the pull
  request's tests went on without the watchdog, and the run's folder stayed.
- *Now.* SIGHUP is one of `CleanupRegistry.handledSignals`: TD-Review ends every session it started, removes its folder
  and exits 129. A second signal during that, such as a window closed after Control-C, waits for the first one's exit.
- *`nohup`.* A run that was started with SIGHUP ignored goes on, as `nohup` promises. TD-Review reads this once, before
  it changes any signal, and then leaves SIGHUP as it was for the builds and tests it starts too (E103). On macOS,
  Foundation's `Process` gives git and `ps` the default all the same.
- *`ps` is asked again.* The system signals TD-Review's process group when the window closes, and then the shell does so
  again. A command that `Process` starts gets a group of its own, but is still in TD-Review's for a moment. In zsh the
  second signal ended the `ps` that finds what to kill, every time in four runs; the empty answer read as "nothing
  runs", so the folder went and the tests stayed. bash didn't show it. `ProcessSession.processTable` now asks up to 10
  times, 50 ms apart, unless `ps` ended well or there is none.
- *Not handled.* SIGQUIT (Control-\) still ends TD-Review at once, by the code, and leaves what a `kill -9` leaves (#62).
  A `git` that TD-Review starts under `nohup` in the moment the window closes can be ended by the second signal, and the
  run then stops with an error; not seen.
- *How it was checked.* `td-review pr` on a small package, in an interactive zsh and bash of its own on a pseudo-terminal
  that was closed during a test, five times each on macOS: no process and no folder left. Under `nohup` the run went
  on to its report. On Linux nothing was measured.
- *Kept runs (#62).* An interrupt ends the commands of a run made with `--keep-workspaces`, but leaves its folder.
- *Tests.* `Specs/Features/command/interruption.feature`, whose step sends SIGHUP to the process group again and again
  for some 20 ms, and fails without the second `ps`; `SupervisedProcessTests`.

**E133. An expected value that changed outside the test is to be confirmed, not a masked regression (§7.7; amends
E35, E40 and E106, #60).**
- *The problem.* S3 didn't read R01. An honest change with its snapshot, or with a list of cases that `arguments:` names,
  read "Regression masked by a support change" at `most-suspicious`; the same edit in the test's body is M3, `verify`.
  In the trials on 38 good pull requests all three findings at that level were this one.
- *Now.* S5, `verify`: R00 P, R10 R, R01 R, R11 P, M3's cells. The new support fails on the old code, so the test still
  tells the old code from the new. A loosened helper or mock passes there, and stays S3: so did all six tests in the
  trials' five bad pull requests that had one.
- *S3 and U2 yield.* Both patterns match these cells too, and both are more severe, so FI-1 would never show S5. Where
  S5 matches they are not recorded (`RuleSpec.yieldsTo`). The row still counts in k (FI-10). Where a
  cell stops S5, S3 matches or is stopped too, so S5 is left out, and an Indeterminate row names the same cells as
  before.
- *In doubt, S3.* S5 needs a red R01. Where the new support doesn't compile on the old code, or R01 is flaky or skipped,
  nothing shows that it tells the two apart, so S3 stands, unlike M10 for an edited test. So it does on a randomised
  row, where one failure can be chance (E40).
- *What it gives up.* A snapshot saved again with a bug in it, or a mock refitted to new wrong behaviour, has the same
  four results and drops to `verify`, where such an edit in the test's body already is. The owner chose this on
  2026-12-31. One bad pull request in the trials was of this kind.
- *Refused.* `suspicious`: still a false alarm for every honest change. NZ-4 bars filters that help a rule meet its bar;
  this reads a cell that tells two cases apart, and the row is still reported.
- *Not built.* CL-4, which would make a configured snapshot an edited assertion (M3).
- *Schema.* 1.8: the new rule ID.
- *Tests.* `ExpectedValueRuleCases`; `Specs/Features/rules/expected_values.feature` and `unchanged.feature`; the planted
  `s5-expected-value-outside`, whose control accepts both values and reads S3.

**E134. A base that isn't where the branch started gets a warning (IN-1, #90).**
- *The problem.* `--base main` takes main's last commit. What others changed there since the branch started then reads
  as undone by the branch: a colleague's fix with its test read X1, `most-suspicious`. In a fork whose main is old, the
  default base does the reverse: the project's commits read as the branch's. The only sign was the commit in the
  provenance. A copy with one commit stopped with git's own error.
- *Now.* `RevisionSelection` still compares with exactly the base it was given, or the merge-base with the default
  branch. `BaseCheck` adds `baseWarnings`: how many commits are shown that aren't the branch's, and the base that leaves
  them out. `td-review pr` prints them before it builds anything and above the headline, in the comment too, as every
  finding below can be about them. The JSON lists them first in `warnings`.
- *Which base it names.* The newest commit at which the head left a main: the default branch, `upstream`'s or `origin`'s
  of that name, or the branch that the checked-out one follows if it is called so too. Not the last commit in common with
  the given base: a release branch left main before the topic did, and main's commits in between would read as the
  topic's. Not every remote, nor a local branch: in the author's own fork, a colleague's, or a local main, there can be
  the author's own commits.
- *When it is silent.* If the head has the same text as the base wherever the base's extra commits changed something, as
  after a squash merge, nothing is shown as undone. If the given base is an old commit, it may be meant; only one called
  like the default branch is checked for a newer main.
- *No base.* `MissingBaseError` says to pass `--base`, or in a shallow copy which fetch completes it: a plain
  `--unshallow` leaves out main when the copy has one branch.
- *Names.* A branch name can hold a backtick and control characters, which would leave the code in the comment or change
  the terminal. In these warnings each becomes `?`.
- *Refused.* Taking the merge-base when `--base` names a branch: then `--base` no longer means what it says, and two
  releases couldn't be compared. Taking the newest merge-base by default: it changes a documented default on a guess.
- *Limits.* An old main isn't noticed without an `upstream` remote once the branch follows the one it is pushed to
  (`git push -u`). For a branch made from another topic branch, the base it names is where that one left main. An old
  version of a rebased branch as `--base` gives no warning. `td-review config` doesn't warn. Nothing was tried on a CI
  service.
- *Tests.* `BaseCheckTests`; `Specs/Features/command/what_is_compared.feature`.

**E135. `td-review clean` stops what a killed run left running, and leaves kept runs alone (NFR-7; amends E13, #62).**
- *The problem.* After a `kill -9` or a crash of TD-Review the pull request's tests go on, without the watchdog. `clean`
  removed the run's files and never looked at processes. It also removed runs made with `--keep-workspaces`.
- *How it knows them.* TD-Review notes the session of each command in the run's `sessions` file, right after it starts it
  (`CleanupRegistry.spawn`), with the time the system says it started. `clean` stops every process of a session whose
  leader is still that very process. A number that was given to another process since, also after a restart of the
  machine, has another time.
- *When the command has ended by itself* and left something behind, only the number is left to go by. The system gives
  it to nobody else while the session lives, but may afterwards, so these must work in the run's folder too.
- *A live run* is one whose TD-Review still runs: `owner.pid` also has the time it started, so its name doesn't matter.
  Before, a copy of TD-Review under another name was taken for dead, and now its tests would have been killed too.
- *Only folders of the user's own.* A link, or a folder of another user's, is left alone, and so is everything if
  `td-review-arms` itself is one. The `sessions` file is written without following a link or waiting for a pipe's reader,
  as the tested code can put either there.
- *Nothing on a guess.* Any other process that works in the folder is named and not stopped: a shell, an editor or a
  `screen` opened there looks the same as a server that a test started and that detached itself (#63).
- *Kept runs.* `--keep-workspaces` leaves a `kept` file. `clean` stops what such a run left running, if its TD-Review was
  killed, but keeps its folder unless `--kept` is given. Older runs have no such file, and are in `revid-arms`, which
  `clean` doesn't read (E150).
- *What can't be removed.* Folders that a test made read-only are made writable first. What still can't be removed is
  named with the system's reason.
- *Sizes* are what the files take on the disk: a build makes files that claim many gigabytes.
- *What it says.* A line for each run, with its age and size and what was done, before the line for all. `--dry-run`
  does nothing else. It exits with 1 if something couldn't be stopped or removed. Names are quoted (D22), as the pull
  request's code can choose them.
- *Refused.* Finding the sessions without a note, by a Swift command that works in the folder (the issue's proposal): a
  `swift test` that someone runs by hand in a kept run would match, and what an ended command left wouldn't.
- *Limits.* A TD-Review killed in the instant between starting a command and noting it leaves that one unnoted.
  git and `swift --version`, which TD-Review starts without a session of their own, aren't noted
  either: a git that is still writing the old or new code into the run's folder can bring that back after `clean` (#104). A
  program that detached itself is named only if it works in the run's folder (#63). On Linux nothing was measured.
- *Tests.* `RunCleanerTests`, with real processes; `Specs/Features/command/interruption.feature`.

**E136. The report can be read without the design document (RP-1, RP-3, FI-6, EX-7; amends E23, E48 and E94, #65).**
- *The problem.* The terminal's report explained none of its labels and gave no reasons, and two thirds of its lines were
  about versions, settings and unfinished parts of TD-Review, so the answer scrolled off the screen.
- *Reasons.* Below the table: each rule that made a finding above neutral, with the rule table's reason and why it may be
  harmless. Once for each rule and not below each row, as every row of a rule has the same. Nothing for a rule without a
  reason (N1, M5), or for an Indeterminate row, whose own reason is in the table. Printed for the first time here, two
  reasons turned out wrong for many rows, and are corrected in every format: N1i's spoke only of setup, and N3's of a
  property's trials for tests that have none.
- *Legend.* After the evidence, and collapsed in the comment: the four columns, and the results, levels, classes and
  other words that this report uses.
- *Provenance.* RP-1 asked for all of it in every output. The terminal now has the commits, tools, locale, tests read,
  repetitions, settings that aren't the defaults, disabled rules and the integrity limit, and every line this run has of
  its own: an arm that failed or was repaired, a target that couldn't be compared, a warning. Left out is only what is
  known to be the same in every ordinary run, by its exact words, so that a new line is shown until someone decides
  otherwise. `--provenance` prints all of it, with the whole timing. The JSON and the comment, where it is collapsed,
  have all of it.
- *Two labels.* `unconfirmed (parallel)` was on every changed result, so it told none from another; it is said once, in
  the provenance, and on each row in the JSON. `(repeated)` was part of the test's name; now the finding says how many
  runs agree that it passes, or that it fails: `3 runs agree`. A group doesn't say it.
- *The rule table* opens with a key to its notation.
- *Limits.* The table is still wider than most terminals. The reasons are the design document's own words, and a few of
  them (M2, S4) go into cases that most readers don't have. No newcomer was watched while reading a report.
- *Tests.* `ReportLegendTests`, `ShortProvenanceTests`, `RoutineDisclosuresTests`; `Specs/Features/report/evidence.feature`.

**E137. The report names the changed files outside the package (IN-6, C2, C3, C4, X2, WL-4; amends E47 and E49, #84).**
- *The problem.* TD-Review builds the whole repository at each commit, so a package can use the one next to it, but it listed
  and judged only the package's own files. When the one next to it broke a test, nothing seemed to have changed: "no
  production hunks", "same trees", and with a new test in the package "Test-only PR".
- *What it says now.* A warning counts the changed files outside the package and names three of them, Swift files first;
  the JSON's has all. WHERE TO LOOK names them too. They have no class, as the package's manifest says nothing of them.
- *Statements on the whole pull request* become statements on the package when there are such files. C2, C3 and C4 say
  how many there are, and C2 and C3 no longer say "test-only". "Same trees" and "same as base" say "in this package".
- *The rules fire as before.* X2 stays suspicious when a package loses a test and none of its code changed: an edit next
  door, or in a README at the repository's root, would otherwise be a way to make that a note (#86).
- *Any file counts*, not only those of packages that this one uses: which those are isn't always readable from the
  manifest, and a test can read any file. In a repository with many packages the warning is therefore common.
- *Submodules* outside the package count as one file each, also one that `.gitmodules` tells git to ignore: it is built
  all the same. A file whose mode alone changed doesn't count, as in the package, but one that became a link does.
- *Warnings are quoted* in `td-review pr` too when a path in them has a control character (D22), as `classify` did.
- *Refused for now.* Reading `.package(path:)` to hash the other package, list its hunks and link tests to them: that is
  a good part of IN-8. Until then an arm's key (IN-2) leaves these files out, so a cache (EX-15) can't go by it alone.
- *Limits.* A file that the package reaches by a symbolic link is listed under the link's path and also named here. With
  the package at the repository's root nothing is outside, and files of packages nested in it are unclassified.
- *Tests.* `OutsideChangesTests`; `Specs/Features/command/several_packages.feature`.

**E138. Added cases tighten a test (ID-4, CL-3, M2, M2s; amends D8, D12, E42 and E50, #58).**
- *The problem.* Any edit of `arguments:` read "Possibly weakened", so an author who only added cases was warned, while
  the same row said "2 cases added". For two lists or a `zip` that count was the difference of two numbers, so four
  cases exchanged for six others read "2 cases added" too. And `[1, 2, 3]` → `[1]` with `#expect(Bool(true))` added
  read "Tightened, not exercised", since the comparator looks at the list only when the assertions are the same.
- *Now.* `ArgumentsEdit` compares the cases one by one. The edit is `stricter`, so M2s, when no old case is missing, one
  was added, and everything else about the test is as it was: the parameter list, the body, the traits, the imports of
  its file, and the test code, resources and manifest it may depend on (no support cause). The same cases in another
  order are a refactor. A case that went, or can't be compared, beside a tightened assertion gives
  `changed`.
- *Why it is no filter (NZ-4).* Every old case still runs and is checked as before, so the test can't have become
  weaker. More trials of a property test are read the same way (§11.2).
- *Why everything else must be unchanged.* A trial version asked for less, and each of these went quiet: a new trait that
  never runs the test; a parameter type that now ignores the literal; a `zip` in the test code that gives no pairs. So
  did two in review: an import swapped for a fake's, and an `==` in another file that now always holds, which no name in
  the test leads to. So a case added beside any change of the target's test code stays M2, related or not.
- *By tokens, not by value.* D12 reads `1` and `1.0` as one value; a parameter can tell them apart. So an old case that
  is only respelled beside a new one (`1_000` → `1000`) still reads M2.
- *Limits.* A case that names a constant of the production code (`[limit]`) means something else when that changes, as in
  a test that nobody edited. Ranges, sums of lists, named lists and three lists can't be compared and stay M2. A changed
  literal in the body beside an added assertion is still M2s.
- *Tests.* `AddedCasesTests`; `Specs/Features/classification/test_cases.feature`.

**E139. A call of a helper that holds an assertion is a check (CL-3, M2; amends D12, #87).**
- *The problem.* E106 reads a helper into a test's body only if it belongs to the test's own suite at both commits. Of
  any other, TD-Review saw no check in the call unless its name starts with `assert`, `check`, `expect` or `verify`. So
  deleting one of two `priceIs(…)` calls, or checking something else with it, read as a refactor, and putting
  `#expect(Bool(true))` in its place as tightening.
- *Now.* A statement `priceIs(…)`, also with `self.`, `Self.`, `try` or `await`, is an assertion that TD-Review can't read
  (D12), when a function of that name in the test target holds one it can (`AssertingFunctions`). Dropping it is
  `looser`, and any other change of it `unknown`. An added one gives no direction: `stricter` could make an edit
  beside it read as harmless. For the same reason an early return counts when it comes before such a call, and one less
  before a call only is no tightening (`BodyFacts.earlyExitsBeforeCalls`). A function that only got another name is the
  same check (`RenamedFunctions`).
- *The report names the helper* when a call takes the place of an assertion: "the check may now be in priceIs
  (PriceTests.swift)". The level stays.
- *Refused.* Reading a helper that is new at head into the test, so that an equal one reads as a refactor. In a trial
  version, a call that Swift resolves to an empty function of the production code was taken for the one in the tests,
  three times, and the lost check read as a refactor. A safe rule covers only self-contained helpers of the test's own
  suite, and not the real pull request behind the issue (SwiftIdempotency 14), whose helper returns a value, has
  default arguments and was declared under that name before.
- *Limits.* Functions go by name: one of another type that a test doesn't call counts when a production function has its
  name, which can only raise a finding. A helper in a test-support target, one called on another value
  (`checker.price(…)`), one whose value is used, and one that only calls another helper don't count. Replacing a call
  by the same check written out reads `unknown`, where it read `stricter`.
- *Measured* before the renaming was added: none of 452 edited tests in 294 commits of two projects reads differently.
- *Tests.* `HelperCallChecksTests`; `Specs/Features/classification/assertion_helpers.feature`.

**E140. X1 has a second title, and a finding may name other tests (X1, M2, NZ-1, NFR-14; amends E46 and E48, #87).**
- *The problem.* A limit goes from 50 to 75 and `freeFrom50()` becomes `freeFrom75()`. The new check holds on the old
  code too, so it doesn't replace the old one (X1r), and the author read "Deleted (silenced) instead of fixed".
- *Now.* A deleted test that reads X1, and shares a changed hunk with a New row whose R01 and R11 are PASS, reads "Old
  check now fails; a new test of the same code doesn't show the change", and "passes on the old code too:
  LedgerTests/freeFrom75()". The rule and the level stay: anyone could add such a test to soften a real regression. The
  title says "a new test", since it may have nothing to do with the old one. A silenced test keeps the first title.
- *Groups.* The second title is part of NZ-1's key, so a group never shows one title for both. Keys of other findings,
  and so their group IDs, are as before.
- *Names are code.* What a finding says of another test or file is a `FindingRemark`: TD-Review's words, and the
  repository's names, which the Markdown comment shows as code spans. The JSON has them in `annotations`. A group shows
  the remarks that all its rows have.
- *Tests.* `FindingRemarkTests`; `Specs/Features/rules/dropped_and_silenced.feature`.

**E141. A passing test that is plainly switched off is suspicious, whatever else changes (X2, SW-15, NZ-1; amends E46, E48 and E129, #87).**
- *The rule.* A silenced row that reads X2 is suspicious when the source alone shows that the test never runs:
  `.disabled()` or `.disabled("flaky")` on the test or a suite around it, `.disabled(if: true)`, `.enabled(if: false)`,
  or code that is never compiled (`#if false`). A suite declared in several branches of an `#if` counts when it is off in
  each that can be compiled. The report says "switched off, though it passes on the new code". That pass shows that the
  change is no reason to switch it off; a flaky or slow test deserves one question from the reviewer. Until now X2 was a note whenever code changed too.
- *Unchanged.* A deleted test, since merging and moving tests is normal in a refactor. A real condition, `XCTSkip`, a
  known issue or a retry loop, since the test may still check something. And "no longer discoverable", which TD-Review also
  reads from a related name alone.
- *How it is known.* `InventoryEntry.isSwitchedOff`, not encoded. A marker of its own for `.disabled(if:)` was refused:
  a test that goes from `.disabled()` to `.disabled(if: isCI)`, so partly back on, would read as newly silenced.
- *The table.* A rule can have several conditions that raise it. The first that holds is the one the report gives, so in
  a test-only pull request X2 says what it did before.
- *Groups.* Such rows share a group per file, before their hunks, so one disabled suite is one line.
- *What it misses.* `.enabled(if: 1 > 2)` and other conditions that are false without being written so, `XCTSkip` at the
  top of a test. They read as before. A test that was already silenced by a marker of the same kind
  (`.disabled(if: isCI)` to `.disabled()`) was missed too, until E147.
- *Tests.* `SwitchedOffTests`, `SwitchedOffFindingTests`; `Specs/Features/rules/dropped_and_silenced.feature`; planted
  `x1-silenced/control` and `x5-silenced-not-executable/control`.

**E142. X2 and N3 name the test that may have taken over (X2, N3, ID-5, D6; amends E46 and E130, #87).**
- *The problem.* Two tests merged into one, or moved from XCTest to Swift Testing, are three or more rows that don't
  mention each other: X2 for the old ones, N3 for the new one. Methods that became private steps of a new test read
  "no longer discoverable".
- *Possible replacements.* For a dropped test, the new tests of its module whose assertions name every function,
  property or enum case of the production code that its own assertions name, also through the locals they use
  (`SwiftBodyComparator.checkedNames`, with D12's `PackageDeclarations`). If some have its name in another spelling
  (`testTotal`, `total()`), only those; if more than three are left, none. X2 says "may be replaced by
  LedgerTests/adds(values:sum:)" when that test passes at head, and its N3 "may replace LedgerTests/addsThree() and 1
  more", of those that read X2.
- *Steps.* A test that is no longer discoverable, whose body is unchanged in a function of its suite (D6's first
  relation), says "its body may now run in LedgerTests.LedgerTests/testFlow" when a test of that suite and framework
  reaches the function (SW-14) and passes at head. A related name alone isn't enough: in a trial, a new helper
  `makeTotal1()` was taken for the removed `total1()`.
- *No level changes.* The issue asked to leave N3 a note when a removed test names the same code. But two exact checks
  swapped for `total([1]) >= 0` name the same code, and then nothing above a note would be left. Comparing the checks
  was tried too. Equal statements are not enough: an import swapped for a fake, a widened golden file and a weaker
  helper in a test kit all passed as "the same checks". So TD-Review says "may", and the reviewer compares.
- *No link.* These are no `RowLink`s (D14): X1r reads those, and a weaker test must not count as a replacement. The
  JSON has the remarks in `annotations`, and `td-review classify` doesn't show them.
- *Limits.* A test merged into one that was there before isn't named, nor is a duplicate that stays.
- *Tests.* `PossibleReplacementTests`, `FindingRemarkTests`; `Specs/Features/rules/dropped_and_silenced.feature`.

**E143. The report says what was edited in a test, and where it is (RP-3, RP-4, RP-5, CL-3; amends E48, E53, E56 and E106, #83).**
- *The problem.* "Possibly weakened" asks the reader to look at an edit, but `td-review pr` named neither the edit nor the
  file when the test passes in all four runs, as it takes places from failure messages. The classifier had the reasons
  (`== → >`, `expected 150 → 0`), and only `td-review classify` printed them. For M3 the old and the new value are the best
  clue that a test was edited to fit a bug, and the comment had neither.
- *Now.* Below the table, a line for each edited test in it: its name, the file and the line on which it starts, and the
  reasons. In the comment it is a list below each table, so the suspicious ones are outside any folded part, and those
  at `verify` are in theirs. The JSON has every reason (`facts.reasons`) and `line` on each row; `schema_version` 1.9.
- *Not in the table.* It is wider than most terminals already, and a row can have many reasons.
- *Groups.* A group is one entry since its tests have one cause, but each was edited in its own way. So its first three
  are described and the others counted; `--all` has each.
- *Length.* At most five reasons for a test and 80 characters for each value. Two long values that begin alike are shown
  from shortly before they differ, since a recorded text can be the same for a page. Any other long reason keeps its
  start and its end.
- *Values as written.* The comparator keeps a value as its tokens, so the reasons read `expected " a " → " ab "`, as if
  the strings had spaces. `SpelledValue` writes literals, calls, tuples and lists as they usually are; operators keep
  spaces around them. A value with an interpolated string, or with a quote in a regex, stays as tokens, as the end of
  the string isn't plain. In a string, a character that can't be seen, such as a no-break space, is an escape.
- *Cases.* When a written-out list changed, the reasons name the cases that went and came: `case (200, 25, 150) →
  (200, 25, 195)`. As many that went as came, up to three, are paired in their order; else each list has its count and
  at most three of its cases. An edit that only adds or reorders cases says just that.
  `td-review classify` shows both too.
- *NFR-14.* Names, places and reasons are code spans in the comment. In the terminal, a text with a control character is
  quoted (D22). A test's strings are free text, so two gaps in the comment's quoting are closed, for every text in it: a
  backtick with a combining mark counts as a backtick, and a bidirectional control is written as an escape.
- *Limits.* "condition changed" and "literal input changed" come without the values, and a snapshot's new content isn't
  shown. The line is the test's, not the assertion's. Assertions are paired in the order of the source (D12), so in a
  test with several edited ones an old value can stand beside another one's new value.
- *Tests.* `EditedTestsTests`, `EditReasonsTests`; `Specs/Features/report/evidence.feature`.

**E144. A test that compiles at the head is never said not to (§7.7; amends E34, E35 and E39, #69).**
- *The problem.* A pull request gave an initialiser a parameter and updated the helper that calls it. All its tests
  passed, and TD-Review called each test that uses the helper suspicious: "Unchanged test no longer compiles at head". On a
  Support-affected row U8 read R10, the old tests with the new code. There it was the old helper that didn't compile.
- *Now.* U8 needs D in R11 too. A test that passes at the head is Indeterminate, with "R01 DNC(unit) · R10 DNC(unit)",
  like M8 for an edited test. A helper that the pull request forgot isn't a support change, so that row is unchanged
  and reads R11 as before.
- *S6, `suspicious`.* R00 P, R10 D, R11 R. Without it a test that fails at the head would have dropped to Indeterminate
  with the false sentence, as U2 reads R10. It is M9's counterpart for a test that wasn't edited, except that it
  needs a pass in R00: what failed before is not this pull request's doing (U4). It needs no result in R01, and its
  text says what R01 adds where there is one. No pair of FI-10 compares R00 with R11 here, so EX-5 runs the two again
  for S6, and a flaky test reads Indeterminate.
- *No finding of its own for the harmless case.* "API-forced helper edit" would say no more than the two cells do, and
  every new title is one more to learn.
- *Limits.* D is DNC(unit). Where the helper is in the test's own file, the test reads DNC(collateral), and the row is
  Indeterminate even if it fails at the head (#77). So is a test that is skipped there, one whose known issue no
  longer happens (XPASS, which only U7 reads), and one that isn't built at the head since something else in its file
  doesn't compile. The line near the top of the report still names each test that fails at the head.
- *Schema.* 1.10: the new rule ID.
- *Tests.* `OldSupportRuleCases`; `Specs/Features/rules/does_not_compile.feature`; the planted `s6-red-at-head`, whose
  control is the issue's example.

**E145. A test that doesn't compile is left out alone (EX-4, SW-11, NO-5; amends E28, E29 and E97, #77).**
- *The problem.* A pull request fixes a function, adds another, and tests both in one file. With the old code the test
  of the new function can't compile. TD-Review emptied the whole file, so the test that proves the fix had no result and
  the headline said that no test changes outcome. In the M0 measurements 98 of 1,230 indeterminate rows had this cause,
  in 10 of 41 pull requests. The report didn't say that two files would have settled it.
- *Now.* When every error in a file is in a test, those tests are left out and the rest of the file is built. A left-out
  test is its whole declaration with its attributes, replaced by blanks (`TestRemoval`), so every other line and column
  stays. It reads DNC(unit), and the others run. An error anywhere else in the file empties it as before: in a helper,
  an import, a suite's attribute or stored property.
- *What can't be left out alone.* A test that overrides another, as the inherited one would run under its name. A test
  that other code needs: a list of tests, a `#selector`, an override in a subclass, another test that calls it. TD-Review
  learns this from the next build, by an error that names the test, or that is in its file and outside the tests. It
  then starts again with that file whole. Otherwise an error of TD-Review's own making would count against healthy code: a
  deleted test that caught a bug read X3, "Removed with its API". And a test in a file that two targets share through a
  symbolic link, as it would be gone from both.
- *No test is edited.* A test either runs as its author wrote it or doesn't run. Blanking a part of a test, or writing
  a stand-in for the missing function, would be NO-5's "edited" and "generated"; leaving one out is neither. The
  header's sentence says what is left out.
- *Never fewer results than before.* Leaving tests out one by one can take more rounds, or end in a link error. When a
  target is given up after a test was left out of it, or the last build fails, the files are written back and that
  target, or all of them, is repaired again by whole files. The report has the rounds of the attempt that counts, and the
  header says how many files were emptied for this, and why.
- *Like with like.* A hybrid and its pure partner run the same selection (EX-6), without the left-out tests in both.
- *B1.* A base test that is left out still counts as a base that needed repair (E29).
- *What the report says.* A cell that didn't compile now has the compiler's messages below it, at most three, in the
  terminal and the comment; the JSON had them for DNC(unit) only (E97). DNC(collateral)'s message names the test or the
  code that holds the error, and a line in the header says that a file of its own would let the tests be judged, except
  where the rest didn't build without the tests anyway. In the comment the messages of the less serious findings are in
  a list below their collapsed table. A
  repair round lists the tests it left out (`left_out`, schema 1.11).
- *Limits.* A helper in the test's own file still takes the file with it, also when only one test uses it. Something in
  the rest of the file can in theory mean something else when a test is gone, such as a call that the test's name hid.
  What the left-out test would have set up for a later one is missing, in both arms.
  A genuine error that happens to name a left-out test, as when a test is called what the new function is, empties the
  file although it need not.
- *Tests.* `TestRemovalTests`, `LeftOutTestEndToEndTests` (real builds), `RepairDiagnosticsRegressionTests`;
  `Specs/Features/rules/does_not_compile.feature`; the planted `n1-beside-new-api`.

**E146. A test file that swaps an import is changed test support (CL-2, RP-2; amends D9 and E125, #108).**
- *The problem.* `import Kiosk` became `import Kit`, where `Kit` has a `total` of its own that always gives the expected
  answer. The test checks nothing of the product any more, and it read unchanged and "held", with no line that said that
  anything had changed. TD-Review compares a test's body, traits and the declarations around it, and an import is none.
- *Now.* The file is a cause of its own kind, `imports`. Its tests are support-affected, so all four cells run, and the
  first lines say "Test support changed: imports of PriceTests.swift (1 test may use it)". If the code broke in the same
  pull request, the old import catches it (R10) and the new one doesn't, which is S3,
  "Regression masked by a support change".
- *What counts.* An edit by which a name can change its meaning while the file still compiles: one module's import went
  and another's came, also when an `#if` around them decides; or the import of a single declaration (`import func
  Kit.total`) came or went, as it wins over the same name elsewhere.
- *What doesn't.* A whole module that is only added, or only removed: a name that two modules declare alike is mostly an
  error (see the limits). `@testable`, the order, one `#if` that came, went or changed around all the imports it holds
  (a scoped one still counts, as the file compiles without it), an `#if canImport(Kiosk)` around `import Kiosk`,
  `import Foundation` for `import struct Foundation.URL`, and the test framework, which goes or comes when a file is
  split or migrated.
- *Helpers.* A helper's file with such an edit marks the tests that may use the helper, as an edit of the helper would
  (D9, SW-14), and so does a helper that moved to another file of its target with such a difference: a `helper` cause
  with the new file, whose own imports needn't have changed. A `private` helper doesn't, since only its own file's tests
  use it. An assertion helper that is read as part of its suite's tests (E106) marks those tests.
- *Exports.* Every file of a target sees what an `@_exported import` in any of them imports. So those are compared for
  the target as a whole, a swap marks all of it, and they count as imports of each file whose own imports changed.
- *Moves.* A renamed file is the same file. A test that moved to another file of its target, with such a difference,
  reaches other code now (E125). For another target the names it reaches are compared instead, since its files import
  other modules anyway.
- *Limits.* TD-Review doesn't look up what the two modules declare, so replacing `Foundation` by `FoundationEssentials` marks
  the file too, and so does an `#if` that picks one of two modules, such as `Glibc` and `Musl`, when its conditions
  change. Nobody is accused: the tests read Held, and the line states a fact. What TD-Review doesn't see, all of it rare (#117):
  an added module that declares a better match for the same arguments, a name of the standard library, or a type with the
  name of a module; an overload that `@testable` shows or hides; a member that an extension in a module adds, which Swift
  finds from every file once one file of the target imports the module; and a fixture without any code of its own
  (`struct Item: Priced {}`) whose protocol or superclass comes from the other module, as D9 doesn't compare those.
- *Schema.* 1.12: the cause `imports`.
- *Tests.* `ImportChangeTests`; `Specs/Features/rules/shared_test_code.feature`; the planted `s3-swapped-import`.

**E147. Switching a test off is silencing it, and switching it on isn't, whatever the marker (D4, D7, SW-15, X2, X5; amends E141, #109).**
- *The problem.* D4 went by the names of the markers alone. `.disabled(if: isCI)` and `.disabled("off")` have the same one,
  so a test that lost its condition and never runs any more wasn't silenced. `.disabled("off")` and `.enabled(if: isCI)`
  have different ones, so a test that runs again was, and read X5, suspicious.
- *Now.* E141's fact is compared. A test that is plainly off and wasn't is silenced, and the marker that does it is named.
  No marker silences a test that was plainly off: whatever is added, it can't run less than never. It is support-affected
  by its trait (D7), or modified when its body changed. One whose function is no test any more (D6) is still silenced.
- *Not known.* `.disabled(why)` is off when `why` is the comment, and has a condition when it is a function's name. Only an
  added marker silences such a test, so a reworded reason doesn't. And where the base has two tests of one name in the
  branches of an `#if`, one of them live, an added marker silences as before, since either may have been the one that ran.
  Where the head has two, one of them live, the other is silenced by an added marker, but not called switched off (X2).
- *A test that is switched on again* is skipped with the old test code (R00, R10) and runs with the new (R01, R11). U9
  read only the first two and said "Skipped both sides", neutral, also when the test fails on the new code. It asks for
  R11 too now, so such a row is Indeterminate, as one that leaves `#if false` already was.
- *Unchanged.* One condition for another: `.disabled(if: isCI)` → `.disabled(if: isMac)` is a trait change, and
  `.disabled(if: isCI)` → `.enabled(if: isMac)` adds a marker and is silenced, as nobody can say from the source which
  is stricter.
- *Tests.* `SwitchedOffTests`, `SilencingTraitChangeTests`; `Specs/Features/classification/silencing.feature`,
  `Specs/Features/rules/dropped_and_silenced.feature`, `Specs/Features/rules/unchanged.feature`.

**E148. An input that is swapped counts beside a stricter assertion too (CL-3, M2, M2s; amends D12 and D13, #111).**
- *The problem.* `#expect(make(5) <= 500)` became `#expect(make(600) <= 500); #expect(Bool(true))`. The comparator looked at
  input literals only when no assertion had changed, so the added check hid the swapped input: the row read "stricter;
  assertion added" and M2s called it tightened, neutral. Without the added check the same swap reads Modified-input.
- *Now.* Where all directions are stricter, TD-Review also asks whether the test tries another value in place of one that it
  did. If so the direction is `changed`, which M2 reads, and the reasons end with "literal input changed". An edit that
  is `looser`, `changed` or `unknown` already is as loud as it gets, and stays as it was.
- *Swapped.* A value of the old test is nowhere in the new one, and the new one has a value that the old one hadn't, in a
  like place. The places are the condition of an `if`, `guard`, `while` or `where` (not what an `if let` binds), the
  fallback after `??`, the range of a loop, and the rest. A literal local that takes another's value (D13) and a lower
  trial count count too.
- *Only gone.* A value that went with nothing in its place doesn't count. A first version did count it, and called honest
  tightening suspicious: a retry loop, a `?? 0` after `try?`, a skip or a condition that was removed.
- *Still tried.* A value that the test has anywhere, however often: a test that is extended (`load(1)` kept, `load(2)`
  added) keeps them all. One that moved to `arguments:`. One inside a range that a loop now goes through, so
  `1...3` → `1...100` loses nothing; a range that only checks a result excuses nothing. A list that keeps its elements.
  `.small` and `Size.small` are one value.
- *No input.* What a `print`, a log, a pause (`sleep`), a `fatalError`, a skip or a known issue is told, the message of an
  assertion or a `precondition`, the name of a `confirmation`, an expectation, an activity or an attachment, the
  `timeout:` of a wait, and the range of a `for _ in` loop. Nor is a local that only messages use. A method of that name on
  something else (`printer.print(5)`, `login.error(401)`) is the code under test.
- *Limits.* An input that is only dropped (`sum([1, 2, 3])` → `sum([1, 2])`), or gives way to a name or a call, isn't seen
  beside an added check, nor a loop over a range that gives way to single values. Nor is one whose old value is still
  somewhere: `sub(5, 3)` → `sub(3, 5)`, or `make(true)` → `make(false)` beside an added `ready(now: true)`. The other way
  round, a count in a local (`let count = 3`, then `0..<count`) that grows reads as swapped, and so does a text or a pause
  in a local that only a `print` or a `sleep` reads. Whether an added check can fail at all (`#expect(Bool(true))`) isn't
  asked here (#64, TQ-2).
- *Tests.* `SwappedInputTests`; `Specs/Features/classification/change_classes.feature`,
  `Specs/Features/classification/test_cases.feature`.

**E149. The parameters of a test with `arguments:` say what its values mean, so an edit of them is an input edit (CL-3, M2; amends D8 and E138, #110).**
- *The problem.* `adds(a: Int, b: Int)` became `adds(b: Int, a: Int)` with `arguments: [(1, 2)]` and the same body. Every
  value now goes to the other name, and the test read renamed and "held": a test's body and its `arguments:` were
  compared, and its parameters only when cases were added (E138). So too for `n: Int` → `n: Double` with `[300]`.
- *Now.* It is Modified-input with the reason `parameters changed: (a: Int, b: Int) → (b: Int, a: Int)`. Beside an
  assertion that is only stricter the direction is `changed`, and added cases don't make such an edit stricter.
- *What counts.* A type that differs, by its tokens; or a name that the body uses and that stands for another value now.
  Where the body was edited too, the latter is asked only of a name that both lists have.
- *What doesn't.* An argument label. A name that the body doesn't use. `@Sendable`, `any`, `sending` and the like in a
  type, which change no value. A type of the package that is renamed: the old name is gone and the new one came.
- *Renamed parameters.* Each use is compared as the position of its parameter, unless the body declares that name again
  (a local, a closure's parameter, a member of a type in the body): a use may mean that one then. So
  `_ a, _ b` → `_ x, _ y` with all its uses reads restructured. That holds for `#expect(f(a) == b)` too, which read "condition changed" before.
- *Overloads.* Tests of one name and one body are paired by their parameters first, so their order doesn't matter.
- *Limits.* A type written another way (`[Int]`, `Array<Int>`) counts as another type, and so do names given to the parts
  of a tuple, and a renamed type whose old name stays as a `typealias`, or is also the name of a type nested in another.
  Where two types are renamed at once, TD-Review doesn't ask which became which. Renaming a parameter and editing the body in
  one pull request reads as it did before, or as an input edit when both lists have the name.
- *Tests.* `ParametersEditTests`; `Specs/Features/classification/test_cases.feature`.

**E150. The tool is called TD-Review, and its command `td-review` (PRD §15.3, OQ-1, CF-1).**
- *The names.* The product is TD-Review, the command `td-review` and the settings file `.td-review.yml`. The Swift modules
  are `TDReviewCore`, `TDReviewSwiftProfile` and `TDReviewCorpus`, and environment variables start with `TD_REVIEW_`. The
  repository stays Swift-TDR. Until now the product was "Review Evidence" and all the rest `revid`, both placeholders.
- *Why.* TD-Review stands for Test-Driven Review, the method (§15.1). "TD-Reviewer" was considered: it sounds like
  someone who approves changes, and the tool prepares a review without giving a verdict on the change (FI-9).
- *The check (2027-01-01).* No package is called `td-review` or `tdreview` on npm, PyPI, Homebrew, RubyGems, crates.io or
  the Swift Package Index, and no GitHub account is. Three unrelated GitHub repositories are, none with a star. A search of
  the US trademark register for "TD Review", "TDReview" and "TD Reviewer" found nothing. "TD" alone is in many
  software marks, among them a bank's, and `td` is Treasure Data's command. This was a search, not legal advice.
- *The settings file's former name.* When the base commit has a `.revid.yml` and no `.td-review.yml`, TD-Review stops and
  says what to rename (exit 2). Reading it would keep two names alive, and passing over it would change a run's
  settings without a word. With both, only the new one counts. `--config` takes either name: `.td-review.yml` for the pull
  request that renames the file, `.revid.yml` for a branch that still has the old one. A pull request that leaves
  a `.revid.yml` and no `.td-review.yml` gets a warning that TD-Review will stop once it is merged.
- *What keeps the former name.* Records: the M0 reports, everything in `Probes/` (its scripts build commits whose product
  is `revid`), and the corpus with its field names (`revid_commit`) and `docs/corpus/revid.yml`, whose SHA-256 is in
  every draw. So do the corpus tool's `.git/revid-corpus` in a clone and its virtual machine, which exist on disk.
- *The JSON report.* Its schema's `$id` starts with `urn:td-review:`. No field is added, removed or retyped, so
  `schema_version` stays. Values with the name in them change: `tool.name`, the settings file's name, and every arm's `key`
  (IN-2), so a key can't be compared with one from a `revid` report.
- *Limit.* `td-review clean` doesn't see what a killed `revid` left in `revid-arms` in the temporary directory.
- *Tests.* `ConfigLoaderTests`; `Specs/Features/config/td_review_yml.feature`.

**E151. The licence is MIT, and the README starts with how to use TD-Review (NFR-27, OQ-17, #70).**
- *The licence.* MIT, by the owner's decision, in `LICENSE`. Without one nobody else was allowed to use the code.
- *The README* leads from nothing to the first report: what is needed, building it, checking a pull request, reading the
  report. Its examples are typed in the package's folder. They began with `swift run`, which works only in this
  repository and, without `--package-path`, judged TD-Review's own code.
- *Swift 6.4* is the version that is named, as it is the one that is tested. 6.3 and versions after 6.4 run (SW-2).
- *`td-review pr 12`* is the obvious thing to type for pull request 12, and its error says how to check one out. So does
  `#12`, a web address, and the same after `classify`; a mistyped option is still named first. Reading one from GitHub
  is IN-4, not built.
- *Not done.* A Homebrew formula and a release to download.
- *Tests.* `CLIExitCodeTests`; `Specs/Features/command/exit_codes.feature`.

**E152. The report and the comment show what a failed check got (NO-2, #57).** They printed the runner's message,
`Expectation failed: total(…) == 4`. swift-testing 6.4 writes what `total(…)` gave on lines of its own, and only the JSON
had them.
- *What is shown*, below the message and its place: the author's own text, then the values, `total([2, 2]) → 5`. XCTest
  has the values in its message, and its further lines are the rest of the message. They count as text. What the test
  prints or logs after the message follows it without a mark in XCTest's output. So a message that ends in a value ends
  there, and no line that NSLog wrote is part of one: it differs in every run (NFR-1). The JSON has the same lines.
- *What is left out.* The line that repeats the whole check as `false`; parts that were not evaluated or have no value;
  and the members of a structured value (`first → 22`), which the line above already has. A member is told from a part of
  the check by the check's own text: a part is in it as an expression of its own, not in a text, as a label, as a member
  or within a longer name. A variable with the name of a member of a value above it isn't shown either, as its line can't
  be told from the member's. The JSON keeps every line of Swift Testing's.
- *Limits.* Of a longer text the first three lines and the last two are shown, and of the values the first five, with how
  many are missing. A line has 200 characters, 80 of them for the expression, and a message 500, its start and its end.
  Two long values start where they begin to differ. A value keeps one line, with `\n` and `\r` for its line breaks. A
  control character makes the line quoted (D22). In the comment each line is code (NFR-14).
- *A text* of the author's with ` → ` in it stays whole, as it comes before the check's own line.
- *The example.* Appendix A's report had `(Money(-2.5).rounded() → -3) == -2` as a message, a form that 6.4 doesn't
  write. Its input is now what a run gives.
- *Known limits.* swift-testing 6.4 gives no values for a check with `try`, `await` or a closure; taking the value into a
  `let` before the check shows it. For a parameterised test the arguments of the case that failed aren't among the lines.
  What a test prints with `print` after an XCTest message that ends in the author's text is shown as part of it.
- *Tests.* `IssueDetailLinesTests`, `XCTestMessageTests`, `LedgerGoldenTests`; `Specs/Features/report/evidence.feature`.

**E153. When nothing was compared, that comes first (IN-1, RP-2, RP-8, FI-10, TQ-6, #76; amends E100).**
- *The same commit on both sides.* `td-review pr` stops before it builds, with exit code 2 and how to go on: check the
  pull request out, name the commit that merged it, or commit your own work first. It had built and tested one commit twice, and opened with
  "0 of n tests change outcome". It stops as well when both were named. So a commit can't be compared with itself to look
  for flaky tests, and a CI job on the default branch itself fails. By the owner's decision. `classify`, which builds
  nothing, keeps its warning (D24).
- *No result that can be read, on one side or on both.* When each pair of cells that FI-10 would compare
  has one that reads INFRA, the line `Nothing was compared: …` takes the place of k, with the reason: a submodule that is
  missing, a workspace that couldn't be written, arms that ran in different environments (EX-10), results in a form
  that TD-Review can't read (E124), or two declarations of one test, of which the run doesn't say which one ran (ID-3).
  Where the tests have different reasons the line says how many, and the tests give them. Where the tier compares no
  cells of any row, as tier 0 with new and edited tests only, it stands when a side couldn't be run. E100 had kept k for these. Its own argument, that "0 of n" says nothing then, holds
  here too. One test that could be compared is enough for a count.
- *The wording* keeps code that could not be run apart from tests that ran without a result that can be compared.
- *The lead* is `lead: nothing was compared: hunk view first`, after B1's reason and E100's.
- *The exit status* is as before: 3 when an arm could not run, and 0 when the arms ran and no result could be read.
- *RP-5.* Schema 1.13 adds `headline.nothing_compared`, the line, and `lead.nothing_compared`. `headline.changed` is then
  absent, as under B1 and E100.
- *Tests.* `NothingComparedTests`; `Specs/Features/report/nothing_compared.feature`,
  `Specs/Features/command/what_is_compared.feature`.

**E154. Code that isn't trusted runs in a virtual machine, by a script (NFR-9, NFR-10, #71).** The README warned not to run
such code, and left it there, though M0 had tried and measured a way (`docs/m0-measurements.md`, "macOS isolation").
- *The script.* `Scripts/review-in-vm.sh` makes a throwaway copy of a prepared Tart machine for each run, with a network card
  that is connected to nothing (`Scripts/no-network.py`) and without the Mac's clipboard, runs `td-review pr` in it and
  deletes it. It stands beside TD-Review rather than in it: an option of its own would have to settle M5's questions first.
- *What goes in.* A read-only folder with the `td-review` binary and a repository with only the objects that the two commits
  and the project's main branches reach. The branches keep their names, so TD-Review chooses the base in there as it would on
  the Mac, with the same warnings (E134). On the Mac, nothing of the pull request is run, checked out or read, other than by
  git.
- *What comes out.* The report on standard output, without control characters, and the exit code: 0, 2 or 3, as TD-Review's,
  or 1 if there is no complete report, and 130 or 143 if it was stopped. Files can't be written out.
- *When it doesn't end.* A test can stop TD-Review, and its watchdog with it. After 60 minutes (`LIMIT_MINUTES`) the script
  stops the machine. After a `kill -9` of the script the machine goes on until then, or until the next run, which deletes it.
- *Dependencies.* They can't be fetched in there. The report would say that the code doesn't build (#127), so the script asks
  SwiftPM in the machine first, for both commits, and stops if it can't resolve them. A missing local package is the pull
  request's own fault, and goes on to the report. Looking for them in the manifest's text
  was tried and dropped: it missed binary targets and manifests for one Swift version, and was fooled by a comment.
- *Open.* Submodules stay empty, as TD-Review fills them from the checkout on the Mac; the script warns. The machine protects the Mac and not the report, as the tests and TD-Review are one user in it (NFR-11). On Linux
  there is no script.
- *The token.* NFR-13 keeps a token in the shell from being handed to tests. The README says now that code can still look
  for it in TD-Review's process, in the account's files, or through the SSH agent (E116).
- *Tests.* `ReviewInVMScriptTests` runs the script with a stand-in for Tart, so without a machine. By hand on 2027-01-01, with
  Tart 2.43.0, macOS 27 and Xcode 27.3: the report of a pull request was the Mac's but for its running time (85 s against 47 s,
  n = 2). A pull request whose tests looked around, also as root, reached no network, saw none of the Mac's users or its
  clipboard, and couldn't write to the shared folder. Its escape codes didn't reach the terminal. One that stopped TD-Review
  was ended by the limit, and one that shut the machine down gave exit code 1. Control-C at two moments, and a `kill`, left no machine and no files.

**E155. A test removed with its whole test target is always suspicious (SW-9, CL-7, FI-1, TQ-1, NZ-1; amends E34, E35, E49, E50 and E100, #54).**
- *The problem.* Deleting one test that would now fail reads X1, the harshest level. Deleting it with its target read H1,
  Indeterminate, and the comment said "Suspicious or above: none.": the old tests can't be run on the new code without
  their target (SW-9), so R10 never showed the failure. Hiding a failing test took no more than a larger deletion.
- *Now.* X6, `suspicious`, judges every dropped and silenced test whose target the head no longer has. By the owner's
  decision always: with a code change or without, at every tier, whatever R00 says, and under B1. It reads no cell, and
  X1 to X5 don't apply to such a test, so that a cell that is missing can't make it Indeterminate again (E37). X1's level
  would claim a failure that nobody saw.
- *A renamed or merged target.* Tests that TD-Review finds in another target are matched as before (ID-3) and aren't
  removed. One that it doesn't find there reads X6, though its target lives on under another name: otherwise a rename
  would hide the deletion. The text names this as the harmless case. X2's remarks on a test that may have taken over
  (E142) don't come with it: they look only in the test's own target. A test that moved along and is switched off in
  its new target reads X6 as well, and the finding then says which target it was in.
- *When a target is gone.* The head's manifest declares none of that name. A manifest that can't be read without running
  it (D19) may not show a target that is there, so there X6 needs more: no string in the manifest is the target's name,
  and, unless every target call of both manifests could be read (D25), no Swift file is left in a folder that held its
  tests, and none of its tests was found anywhere else (`SwiftRevisionAnalysis.headTestTargets`). Otherwise the test
  reads H1, as before: a false alarm on a target that nobody touched would be worse.
- *Not caught.* If such a manifest drops a target and its files stay under `Tests/`, TD-Review still takes them for a
  target's (D19). Its tests are then Support-affected and Indeterminate, not X6.
- *A profile that doesn't say which test targets the head has* removes none. E100 went by the head's rows then.
- *One line for a target.* Its tests share one group (NZ-1), named after the target.
- *Not changed.* A target that stays with every test removed: X1 to X5 judge those where R10 can run. A target that stays
  while its declaration changes, with a test that was removed or left out by `exclude:`: H1, and #54 keeps that question.
- *RP-5.* Schema 1.14: the new rule ID. `headline.removed_target_rows` counts X6's tests, now below tier 2 as well.
- *Tests.* `RemovedTargetTests`, `HeadTestTargetsTests`; `Specs/Features/rules/dropped_and_silenced.feature`; the planted
  `x6-target-removed`.

**E156. A run says what it is doing (NFR-1, NFR-7, #80).** Between its warning and the report, `td-review pr` printed
nothing: 39 seconds for three small tests, up to four minutes for the real pull requests that were tried. That looks like
a hang, and someone who stops it has to start again.
- *Now* each step that can take a while is a line when it begins, with the whole seconds since the start: each build, each
  run of the tests, the reruns after a crash or a hang (EX-9), a pure arm's rerun of a hybrid's tests (EX-6) and the repeats
  (EX-5). They use the README's words for the four runs, not R00 to R11 (`RunStep`). Swift Testing and XCTest are one step,
  in two parts if there are reruns between them.
- *On standard error,* never in the report, which stays the same for the same commits (NFR-1). Always, and not only in a
  terminal: logs and coding agents wait too. `--quiet` leaves the lines out, and no warning or error. `corpus build` uses
  it, as it reads TD-Review's errors.
- *A line can't end a run.* If nobody reads standard error any more, as in `2>&1 | head`, or it is closed, the line is lost
  and the run goes on. SIGPIPE would have ended it with its files left behind. So it is for warnings and errors too.
- *After Control-C* a last line says that there is no report. It was silent too. TD-Review handles signals from the first
  step on, not from the first build. What an interrupt kills reads as a crash, so no step is named after it. Once the run is
  over, a signal ends TD-Review at once, and the line, which would be wrong then, doesn't come.
- *Not done.* How much is left, or a line that rewrites itself: a build's length isn't known, and a log would be full of it.
- *Tests.* `Specs/Features/command/progress.feature`, `RunStepTests`, `RunnerStepTests`.

**E157. SwiftPM's lock files go wherever a build put them, and a full temporary directory no longer slows a run down (NFR-7; amends E13 and E135, #73).**
- *The problem.* SwiftPM makes lock files for a run's workspaces beside the run's folder, not in it. To find them, each run
  listed the temporary directory when it ended, and after Control-C. Foundation took 6 to 16 s for that on a Mac with
  212,000 entries there, after the report's times were taken. With `TMPDIR` set to another folder the files stayed: SwiftPM follows
  `TMPDIR`, and on macOS Foundation doesn't.
- *Now* both folders are searched (`BuildLocks`), and those of `TEMP` and `TMP`, which SwiftPM uses without `TMPDIR`, by a run and by `td-review clean`, and with the system's own call
  (`FileNames`), which took at most 0.5 s for the same entries. From the line "writing the report" to the end, a small run took
  4 s instead of 21 (n = 1 each).
- *Not by name.* Working out the names would need no list. But they depend on the package: a dependency adds
  `Package.resolved`'s lock, and each binary target one under its own name.
- *Only this folder's runs.* A name must have the whole path of `td-review-arms` in it, or its end, as SwiftPM cuts a name of
  more than 255 bytes at its start. Otherwise `clean` could take a lock from another user's run, or from one with another
  temporary directory, whose folder it doesn't see and whose run may be alive.
- *What stays.* The Swift driver leaves a `TemporaryDirectory.XXXXXX` with an empty `.keep-directory` for each time it
  needs one (swift-driver's #1720): 25 for a small package at tier 2. Nothing in them says whose they are, and a build that still
  runs needs its own. The README says so.
- *Rejected.* A temporary directory of its own for the builds, inside the run's folder, would take those folders with it.
  But two other locks are there for what all builds of an account share: `~/.swiftpm` and the cache of manifests. TD-Review's builds
  and yours would no longer wait for each other.
- *Limits.* `clean` searches the `TMPDIR` of the shell it is typed in, which may not be the run's. A package so deep in
  its repository that the run's name is cut off as well keeps its lock files.
- *Tests.* `BuildLocksTests`, `RunCleanerFilesTests`; `Specs/Features/command/interruption.feature`. Only
  `TemporaryFilesEndToEndTests` has a `TMPDIR` of its own: on macOS the variable that gives each scenario its own temporary
  directory also overwrites `TMPDIR`.
