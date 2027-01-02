# CLAUDE.md

The product spec is `docs/TDR PRD v1.0.md` (~1,660 lines). Grep it by requirement ID
(`IN-`, `ID-`, `CL-`, `EX-`, `NO-`, `FI-`, `SW-`, …) rather than reading it whole.
Section map: §6 concepts, §7 behavior-matrix requirements and rule table (§7.7),
§9 reporting, §11 profile contract, §12 Swift profile, §16 roadmap, Appendix A golden fixture.

## Conventions

- Cite the requirement ID in doc comments where code implements one (e.g. `/// SW-13: ...`).
  `swift run doc-lint` (the M0 doc-lint, E82, E83) checks that every requirement, decision and §
  reference resolves, and that an acceptance string whose sentence names an Appendix A golden occurs in it
  (`GoldenQuoteLinter`, E122); `RepositoryDocLintTests` runs it in `swift test`.
- `TDReviewCore` stays language-neutral: nothing Swift-specific (SwiftSyntax, SwiftPM, XCTest)
  goes there. Swift mechanisms live in `TDReviewSwiftProfile`.
- Outputs must be byte-identical across runs (NFR-1): sort anything that comes from a
  `Set` or `Dictionary` before encoding or printing.
- No bill-of-health wording in any output string (FI-9). `DenyList` enforces it; run new
  templates through it in tests.
- Swift 6 language mode, nonisolated by default. Tests use Swift Testing, not XCTest.
- `Specs/` is living documentation (#27): `Specs/Features/**/*.feature` run as Swift Testing cases through
  SwiftGherkin. Behaviour a feature states changes in the feature too; a new rule needs a scenario or an entry in
  `RuleCoverageTests`; a new phrase goes in `Specs/STEPS.md` and has a wrong result its Then fails on
  (`VocabularyTests`). `@undecided` states today's behaviour, `@wip` is not expected to pass.
- SwiftLint uses the shared config at `../SwiftLintConfig/.swiftlint.yml`; keep `swiftlint lint`
  at zero warnings. `file_types_order` wants supporting types before the main type, so one
  type per file is simplest.

## Commands

```bash
swift build
swift test
swiftlint lint
swift run td-review inventory --package-path <pkg>
swift run td-review classify --package-path <pkg>             # base: merge-base of HEAD and the default branch
swift run td-review classify --base <rev> --head <rev> --all  # --all: text only (D24)
swift run td-review classify --base <rev> --head <rev> --format json  # JSON always has every row
swift run td-review classify --base <rev> --head <rev> --support-scope callgraph  # CL-2 narrowing (SW-14), header says narrowed
swift run td-review pr --base <rev> --head <rev>                # Tier 2: R00, R01, R10, R11 (--tier 0/1)
swift run td-review pr --base <rev> --head <rev> --format markdown  # RP-4's PR comment
swift run td-review pr --base <rev> --head <rev> --resolution-cutoff 2025-03-14  # EX-10: no-lock-file cutoff (default: today, UTC)
swift run td-review pr --base <rev> --head <rev> --pass-env NAME  # NFR-13: pass this variable to builds and tests (E116)
swift run td-review config --explain                            # resolved .td-review.yml values and their sources (CF-3)
swift run td-review rules                                       # prints the rule table (= docs/rules.md)
swift run td-review schema                                      # prints the PR JSON schema (= docs/schema/td-review-pr.schema.json)
swift run td-review clean                                       # stops and removes what killed runs left (E135)
swift test --filter '^TDReviewSpecs\.'                          # the feature files in Specs/Features and the tests of their steps
swift run doc-lint                                          # every requirement, decision and § reference resolves (E82)
TD_REVIEW_WRITE_RULES_DOC=1 swift test --filter RuleDocument     # regenerates docs/rules.md
TD_REVIEW_WRITE_SCHEMA=1 TD_REVIEW_WRITE_GOLDEN=1 swift test --filter "PRReportDocument|MarkdownComment|LedgerGolden"  # schema and goldens
TD_REVIEW_WRITE_GOLDEN=1 swift test --filter InventoryGolden      # ID-1's frozen inventory (docs/conformance/inventory-fixture.json)
TD_REVIEW_E2E=1 swift test --filter EndToEnd                     # the end-to-end runs (~3 min)
TD_REVIEW_E2E=1 swift test --filter UseCaseAcceptance            # UC-1 to UC-4 on real PRs (~3.5 min, E62)
TD_REVIEW_E2E=1 swift test --filter WatchdogActivityEndToEnd     # E110–E112: long targets go on, later helpers are not suspects, stopped XCTest reruns (~4 min)
swift test --filter Planted                                  # planted fixtures: key format + catalogue (E96)
TD_REVIEW_E2E=1 TD_REVIEW_NETWORK=1 swift test --filter PlantedArmTests  # every planted fixture through td-review pr (~30 s per variant)
TD_REVIEW_E2E=1 TD_REVIEW_BIN=.build/release/td-review swift test --filter PlantedArmTests  # same, against a prebuilt binary
TD_REVIEW_E2E=1 TD_REVIEW_PLANTED=x3-removed-with-api,n2-new-api swift test --filter PlantedArmTests  # only these fixtures
TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue    # regenerates planted catalogue.json and its README tables
swift run corpus frame --as-of YYYY-MM-DD [--packagelist <sha>]   # network (gh): docs/corpus/frame.json, frame-repos.jsonl
swift run corpus draw --name <n> --split tuning|evaluation --repos <m> --per-repo <k> [--offline]
swift run corpus draw --name <n> --replay                     # offline; exit 1 when draw.json's bytes differ
swift run corpus fetch --draw <n> --clones <dir>               # network; clones outside this repository
swift run corpus screen --draw <n> --clones <dir>              # offline static screens: screen.json, sheet.tsv
swift run corpus build --draw <n> --clones <dir> --td-review .build/release/td-review [--open] [--only <id,...>]  # runs third-party code
swift run corpus sheet --draw <n>                             # regenerates sheet.tsv, keeping its key columns
swift run corpus ledger                                       # every subcommand takes --corpus <dir> (default docs/corpus)
python3 -I Probes/Labelling/pilot.py tuning-1 > docs/corpus/labelling/tuning-1/pilot.tsv   # labelling (E118): docs/corpus/labelling-coordinator.md
swift test --filter TDReviewCorpusTests                          # the corpus tool's tests (no network)
```

`classify` reads committed trees only (`git ls-tree` / `cat-file`, NFR-4). With the default
`--head` it exits 2 on a dirty tracked tree (D17); git and usage errors exit 2 (RP-8), and so
does a package path with no `Package.swift` at either revision (D23). A bad `--base` / `--head`
throws `InvalidRevisionError` (names the option, git's message on a second line); an empty one
fails `ClassifyCommand.validate()`.

Text layout (D24) lives in `ClassificationRowLayout`: rows by class, support-affected rows
collapsed per test target with the cause list once; `--all` affects text only. The IN-6 warning
is shortened only in the renderer (`ClassificationDisclosures.unclassifiedWarning(_:shownPaths:)`);
`ClassificationResult.warnings` and the JSON keep the full list. So is the one on changed files outside the package
(`OutsideChanges`, E137), which also limits C2, C3, C4 and the key lines to "this package" when there are any. The same-commit warning comes
from `ClassificationDisclosures.selectionWarnings(_:)`, added by the CLI. D9's out-of-reach
support items (test suites the other revision lacks, private items of one-side files) are
filtered in `SupportItemReach`; a suite whose tests were matched across a rename, nesting or move is compared with
its old self (`SuiteCounterparts`, #41), and an unedited test nothing else marks is compared by the declarations its
names resolve to (`LexicalReach` over `LexicalLookup`, `InventoryEntry.reachedSupport`, never encoded;
`SupportReachChange`, #42), with the resources and test-support helpers of the targets it moved between
(`SurroundingsReader`, asked only when a body moved between targets, #48). `TDReview.main()` maps
ArgumentParser's usage exit (64) to 2; `--help` / `--version` still exit 0.

Each revision's targets come from `SwiftPackageLayout.parse(manifest:paths:manifestName:)`, a
SwiftSyntax read of the manifest `ManifestSelection` picks for Swift 6.4 (SwiftPM's `findManifest`:
an exact `Package@swift-6.4.0/6.4/6.swift`, else the highest `Package@swift-<version>.swift` unless
`Package.swift`'s supported tools version is at least its, read by `ManifestToolsVersion`, E84) that
never runs it (D19, NFR-8); a settings-only `for target in package.targets` loop and a
top-level `package.targets.append` stay static (`SettingsLoop`, E85); any other
non-static manifest falls back to the SwiftPM convention with a header disclosure (where a file
SwiftPM would not build by its path is `other`, `SwiftPMFileRules`, E99; target calls it spells with literals
keep their roots and a `Tests/` file no read root holds is `other`, `LiteralTargetRoots`, D25). A target without `path:`
is rooted by `PredefinedRoots`: its own folder, or all of `Sources/` / `Tests/` when it is the only one of its group
and the tools version is 5.9 or later (D26). `td-review inventory` reads the same layout from the files on disk
(`PackageCheckout`, listed by `CheckoutWalk` as a `TreeListing`).
`SwiftClassification.layoutDisclosures(base:head:)` shows both sides' lines. Classify a path
with `SwiftPackageLayout.classify(_:)`; `SwiftPathClassifier` is the convention-only wrapper.
`GitRepository.tree(at:under:)` expands directory links (D20; `LinkedFileNames` gives a Swift file that a test target
reaches by several paths one name, which `FileIDIndex` and `PackagePaths` read reported paths as) and spells non-UTF-8 paths with
octal escapes (`PathSpelling`, D22).
Each `InventoryEntry` carries SW-14's `contextMembers` / `contextHash` (`TestContextBuilder`, by-name call
graph over the target's support declarations; member spelling is TDReviewCore's `ContextMember`). They are read only
by `--support-scope callgraph` (CL-2, E79), where `SupportAnalysis` narrows named support items and literal-named
resources to the rows that reach them and flags the rest `narrowed`; manifest, test-support-target and nameless
causes stay target-wide.
Assertion helpers (E106, #13): classification reads both revisions at once
(`SwiftTestInventory.snapshots(base:head:package:)`, from `SwiftClassification.analyze`; one `ModuleScan`
per target keeps the syntax), and a function declared in a test suite type (or an extension of it) that only that
suite's tests call directly (arguments that bind to its parameters, `CallLabelMatcher`), unique by base name in the module, qualifying at both revisions
(`AssertionHelperQualifier`) with an assertion recognised by form at either, is folded into its callers
(`AssertionHelperFolding`: its declaration prepended to the caller's statements for `BodyFactsExtractor`). The caller's
`InventoryEntry.fold` (`AssertionFold`: `FoldedHelper`s, the fold hash, the composite `BodyFacts`) is never encoded;
`bodyHash` stays raw (ID-5, D6 pair on it); `ChangeClassifier` reads `foldedBodyHash`, the comparator `comparedBody`;
the folded helper is no support item or context declaration; callers carry `folded-helper`; failures and diagnostics
inside a folded helper read `assertion` / DNC(unit). `td-review inventory` (`snapshot(of:layout:)`) never folds.
A statement that calls any other test-target function holding an assertion (`AssertingFunctions`, E139) is an opaque
assertion of the test, in a fold with no helpers; the function itself stays test support.
What a rule needs from the package's other files (moved tests' surroundings, renamed helpers, superclasses of other
targets, `OutsideSuperclassScan`, files that left their target, `FilesOutsideTargets`) it asks `PackageSwiftFiles`, made
once per `analyze`: linked files under their one name, each revision listed and each text read once (#48).
`SwiftBodyComparator` pairs the two versions' locals (`LocalBindingPairing`, D12) and tells a renamed helper from
another function by what the package declares (`PackageDeclarations`, #48), read only when a local's value, or what an
assertion compares with a fixed value (`SubjectComparison`, #119), names other functions, properties or globals than it
did. `AssertionMatching` decides which assertion is which.
`docs/classification-decisions.md` (D1–D26) is binding for classification behaviour.

Execution readers (`Sources/TDReviewSwiftProfile/Execution/`, model in `Sources/TDReviewCore/Execution/`)
follow `docs/execution-decisions.md` (E1–E12): `SwiftTestingStreamReader` reads the event stream at
the pinned versions 6.3 / 6.4 only (SW-2; no underscored field is decoded), one segment per test
process (SW-19); a test target built with a swift-testing of its own, whose version is not read, reads INFRA with no rerun (`UnreadStream`, E124); `XCTestResultReader` reads `--parallel` xUnit plus the console (SW-3),
in the platform's `XCTestConsoleDialect` (E112: Linux's lines name no module, so `CorelibsAttribution` / `CorelibsOwners` match outputs to xUnit's failures in
order, reading them twice where namesakes ended differently; `CorelibsCrashLines` takes SwiftPM's crash lines out, `CorelibsProcesses` / `CorelibsOutputEnd` tell one
process's text from the next, `CorelibsDumpScan` whose backtrace it is; `SwiftBacktraceTrimmer` cuts a crash log's backtrace to the crashed thread;
macOS's is `DarwinConsole`, which finds XCTest's lines after text a test left unfinished, `XCTestConsoleMark`, and believes a running test only about itself, E113; both split
an issue's path from such text with `XCTestIssuePath`). Failure
sites (NO-3) come from `FailureSiteLocator`, built from the arm's inventory and `SetupSpanFinder`; a
`#fileID`-spelled path names its test file through `FileIDIndex` (E90). Rows and results carry the test target's
name; runners, `--filter` and `#fileID` carry its module's, and `TestModuleNames` translates at that boundary (E119).
A row finds its result with `MatrixBuilder.reading(for: TestDeclaration, in:)`: declarations that share a key and a
file (`#if` twins, overloads) are told apart by the runner's line, and XCTest twins, which have none, read INFRA.
Two rows can share a `key`, so key per-row data by `MatrixRow.identity` (E119).
Their tests read the committed captures in `Probes/StreamProbe/Captures/swift-6.4/`; after changing
a probe, rerun `Probes/StreamProbe/run.sh` and commit the new captures (Linux's, `swift-6.4.4-linux/`, with `run-linux.sh`, Docker;
`Probes/XCTestConsoleProbe` likewise on both platforms; `Probes/OwnTestingProbe`, E124, macOS and network). The other M0 probes
(`Probes/CrashProbe`, `EnvProbe`, `ShrinkProbe`, `CostStudy`, `WidthProbe`) are not read by tests; their
results are in `docs/m0-measurements.md` (`WidthProbe`'s, E101's in-flight count, in its README).

`td-review pr` (E13–E33) is `SwiftMatrixPipeline`: `SwiftClassification.analyze`, then one `SwiftWorkspace` per
production revision written by `GitRepository.export` (never the checkout). Each hosts its pure arm, then
its hybrid: `OverlayPlan`/`HybridOverlay` swap the other revision's test and test-support roots in (SW-8),
`ManifestDrift` gates targets whose declarations differ (static, SW-9; an unchanged non-static manifest
that reads no files gates per target on the convention layout, E86; one notion of static, E91), and `SwiftWorkspace.repair` leaves out
what does not compile (whole build, then `--target T` rounds; `SwiftBuildLogParser`, `DNCContextFinder`, EX-4): a
test that holds the error is blanked in its file (`TestRemoval`), a file with an error elsewhere is emptied, and a
target that then doesn't build is repaired again by whole files (E145). `SwiftArmRunner` runs one Swift Testing and one `--parallel` XCTest invocation (a hybrid only its
selection, which the pure partner reruns, EX-2/EX-6; each `--filter` batch is a `FilterBatch` whose candidates
are the tests its patterns select, E104; a skipped hybrid runs and swaps nothing and
`HybridSelectionDisclosure` says so, E92), with EX-9 reruns by whole runner ID (E101:
`CrashAttribution.attribute` reruns the tests that were running alone, halves a crashed group of more than 8
(a stopped one, or one with no results, only when the budget cannot run each alone, E120, E121), runs the rest
together, at most 100 rerun processes per run, and after a stopped run or one with no results 300 more until
10 are stopped (`RerunOvertime`, `XCTestOverflow`); tests that hang only together are searched for
(`JointHang`, E121); CR1 needs every running test examined, recorded per run as `UnreproducedCrash`);
`MatrixBuilder` (TDReviewCore) applies FI-10 pairs per class and EX-5 repeat
requests; `MatrixRenderer` prints it, headline first. Every command runs under `SupervisedProcess`: its own
session (`ProcessSession` kills descendants in
other process groups and orphans), the signals TD-Review handles at their defaults and no blocked signals (E103), only descriptors 0–2 (E108; every `Pipe` capture uses `readToEndAndClose()`), an activity watchdog (`Watchdog`; a Swift Testing run's activity includes its targets' live streams under the
process's `TMPDIR`, `ActivityDirectory`, since swiftbuild writes the channel file only at exit, E110; after it fires, a test process that started later is not running and its tests wait in the pool, `ProcessOutcome.stoppedAt`, E111; its deadlines on `SupervisionClock.awake`,
`SuspendingClock`, so machine sleep is not inactivity, E95), and `CleanupRegistry` for SIGINT, SIGTERM and, unless under `nohup`, SIGHUP (E132). It also notes the session of each command that `SupervisedProcess` starts (not git's) in the run's folder, by which `RunCleaner` (`td-review clean`) finds what a killed TD-Review left (E135). SwiftPM's lock files are beside that folder, or in `TMPDIR` (`BuildLocks`, E157); list the temporary directory with `FileNames`, not Foundation, which takes seconds when it is full. Test
processes get only `SwiftDeterminismControls.testEnvironment` (`LC_ALL=C`, E105; on macOS their fresh home's own empty
default keychain, `TestKeychain`, E109; macOS still shares Foundation's temp dir and
UserDefaults; E15); builds and resolution get only `SwiftBuildEnvironment`'s list (E116, NFR-13; `--pass-env NAME` adds one to builds and tests, and its value reads `<NAME>` in reports),
and `LocalRunWarning` goes to stderr before the first build (NFR-9). `RunStep` lines follow it there, one as each
step begins (`MatrixRequest.onStep`, E156). EX-10's locale is `LocaleProbe` (E102): `td-review pr` runs its own hidden
`td-review locale-probe <file>` once per run under `testEnvironment` (`ArmSettings.localeProbe`, `.notConfigured` in
in-process tests), and `LocaleReading` gives the fingerprint's `locale` value. Report paths under the run's scratch
directory read `<run>` and SwiftPM's `/TemporaryDirectory.XXXXXX` reads `.<tmp>` (`RunPathScrubber`, E89), the
machine's temporary-directory root `<tmp>` and the home directory `<home>` (`MachineRoots`, E93, E114); `PackagePaths` applies it before a log is
bounded. A failed build's log is on its arm (`build_log`), not in its DNC(target) cells (E93).
A production revision with no committed `Package.resolved` resolves under EX-10's cutoff in its workspace
(`CutoffResolution`, E81) before the first build, so its hybrid inherits the pins (SW-9).
Build-log captures for the parser tests are in `Probes/HybridProbe/Captures/swift-6.4/`.

Findings (§7.6–§7.8, `docs/execution-decisions.md` E34–E50): the §7.7 rules are data in
`Sources/TDReviewCore/Rules/` (six family enums, verbatim PRD texts, `RuleTableValidator` checks the
invariants at load); rule-ID cases are spelled `.u01`, `.m2s`, `.x1r` (raw values are the PRD IDs).
`FindingsEngine` (TDReviewCore/Findings) runs CL-8, pass 1, `CrossRowAnalysis` (claimed hunks, X1r,
N3/X2/X3 raises), pass 2, then run-level rules, NZ-1 groups, `FindingsHeadline` and TQ-1. Per row,
`RowJudge` builds `CellView`s, `RowEvaluator` matches/mismatches/stops each alternative (mismatch
beats stop; a matched rule's named D/declared cell clears the others; XFAIL reads as P where no read cell is
green, `MatrixRow.knownIssuePasses`, but for `RuleTableValidator.withoutKnownIssues`, whose rows U10, N6 and
N7 judge; one not seen on the old code, `hasNewKnownIssue`, stops every rule milder than `verify`: E127), and `PrimarySelector`
applies FI-1 with E37's ceiling (a stopped rule that could outrank the matches makes the row
Indeterminate). FI-5's `RuleEnumeration` checks every combination and feeds `docs/rules.md`,
which a test compares byte for byte. WL-1 linkage is `SwiftLinkage` (TDReviewSwiftProfile/Linkage:
in-process Myers diff, SwiftSyntax changed symbols and referenced names, helper index, the tests a test
calls by Swift's lookup, `SwiftCalledTests` (E123), module reach); `SwiftMatrixPipeline+Findings` builds it, adds X3's diagnostic hunks after the repeats and
runs the engine. `FindingsReport.headFailures` (`HeadFailures`, E126, #66) is the headline's "n tests fail on the
new code: …" line (`HeadFailuresRenderer`), read from R11's cells and no finding. `FindingsReport.removedTests`
(`RemovedTest`, `RemovedTestsRenderer`, E129, #86) names the deleted and silenced ones. X6 alone judges one whose whole
target is gone (`FindingsContext.targetIsRemoved`, `SwiftRevisionAnalysis.headTestTargets`, E155); it reads no cell. A Swift production file whose
tokens stay the same (`SwiftCode`, `LinkageReport.sameCodeFiles`) doesn't stop a PR from being test-only
(`ProductionDiff`), nor does a README, CHANGELOG or LICENSE at the package root (E131). `FindingsReport.supportFiles` (`SupportFileChange`, E125, #81) is the headline's
"Test support changed: …" line (`SupportFilesRenderer`), a fact and no finding; an S finding names its
support files as places (`FindingTableEntry.places`). A name from the repository in a finding is a `FindingRemark`
(E140), which the comment shows as code: where a check may be now (M2, E139), which new test may have taken over (X2, N3:
`PossibleReplacements`, E142), or doesn't show the change (X1's second title). What was edited in a test, and where it is (E143), is `EditedTest`, from
`RowFacts.reasons` and `MatrixRow.line`; values in reasons go through `SpelledValue`. `MatrixRenderer` switches to `HeadlineRenderer`/`FindingTableRenderer`/
`FindingsProvenance` when `MatrixReport.findings` is set. WL-4's hunk view is `HunkView` (model) and
`HunkViewRenderer` (E51); TQ-6's `LeadOrder` (E52) lives in `FindingsReport.lead` and decides whether
the table or the hunk view prints first. A head whose own build failed (R11 build-failed) is `HeadBuildFailure`
(E100, `FindingsReport.headBroken`; `MatrixHeadline.headBroken` without findings): the head line after B1, no k,
the lead says why, and a gate naming its arms outranks H1. `--format json` writes `PRReportDocument` (E53, RP-5): a
snake_case wire model with `schema_version` (1.8: E93's `build_log`, E94's `timing`, E100's `head_broken`, E106's
`folded-helper` flag and `helper-file` place), separate
from the internal Codable types. Its schema is
built in code (`PRReportSchema`, E54), committed as `docs/schema/td-review-pr.schema.json`, and checked
in the tests by `SchemaValidator`; a new field or enum case needs the schema updated and both files
regenerated. `docs/conformance/ledger-pr42-m1.json` is Appendix A's document (E55). `LedgerGoldenTests` holds Appendix A's
M1-variant golden. `--format markdown` is `MarkdownComment` (RP-4, E56, `Reporting/Comment/`): it reuses the
terminal's entries, hunk view, legend and provenance lines. The terminal prints `ShortProvenance` unless `--provenance`:
it leaves out only what it knows to be the same in every ordinary run (`RoutineDisclosures`), so a new line shows up.
`ReportLegend` explains the labels a report uses; a new outcome, level or class needs its meaning there (E136). Anything a test, runner or repository supplies goes through
`MarkdownText.code` / `htmlCode` / `fenced`, never `prose` (NFR-14; the hostile-input test enforces it).
Appendix A's comment and terminal report are golden too (`ledger-pr42-m1.md`, `.txt`).

Timing (NFR-1, NFR-15, SM-8, E94): `RunClock` (TDReviewCore/Timing, `MatrixRequest.clock`; tests inject a ticking
one) times every `swift build` (`SwiftWorkspace.buildTime`), every `swift test` by channel and activity
(`SwiftArmRunner.timing`, `TestProcessTiming`) and the pipeline's phases; `ArmContext.book` files each under the arm
whose tree it served (`ArmTiming`: export, resolution, swap, build + repair rounds, rebuild, tests, selection tests,
reruns, repeats). `RunTiming` lives only in `MatrixReport.timing`, never in arms, rows or keys; `TimingRenderer`
prints it last (text after the warnings, the comment in a final `<details>`), the JSON as top-level `timing`
(absent when unmeasured, so goldens never carry it). Head build+test is R11's resolution + build + own tests.
A test comparing two runs compares everything but the block (`TimingStrip` in the tests) and says so.
`RunClock` also reads `SuspendingClock` (`awake`); a run whose two clocks differ by more than 1 s records
`RunTiming.suspendedSeconds` (the "asleep" line, JSON `suspended_seconds`, E95).

`RevisionSelection` picks the base (IN-1); `BaseCheck` adds `baseWarnings` when it isn't where the branch started, and
`MissingBaseError` says what to do without one (E134). The report opens with those warnings.

Configuration (CF-1–CF-3, E57–E61) lives in `Sources/TDReviewCore/Config/`: `ConfigLoader` reads the **base**
commit's `.td-review.yml` (or `--config`'s file), `TDReviewConfig.parse` (Yams node tree, every error with its line)
gives the file's values, and `ResolvedConfig` applies command line > file > profile default and records each
key's source (`ConfigReport` in the header and the JSON). `test_support` and `snapshots` become
`ClassificationDeclarations`, passed to `SwiftClassification.analyze` / `SwiftPackageLayout.parse`; the overlay
swaps declared snapshots and support targets. `known_flaky` is `FindingsContext.knownFlaky`; `KnownFlaky`
demotes after the verdicts (the `.knownFlaky` pseudo-rule, like `.gate`, is not a §7.7 table rule), and the headline
names what it demoted from suspicious or above; `KnownFlakyChange` is the PR's own edit to the list, which the
warnings name (E128). `pinned`
goes through `ArmSettings.pinned` into every test process, the fingerprint and the controls;
`SwiftDeterminismControls.checkConfigured` refuses TD-Review's own variables. A new key needs `TDReviewConfig.keys`,
the parser, `ResolvedConfig.entries` and the schema regenerated.

Planted fixtures (§13.3, E96) live in `docs/conformance/planted/`: per fixture a `base/` tree, a `head/` (and
optional `base/`) overlay per variant, and `expect.json`, the answer key (format in that directory's
README). Every fixture has a control variant where its rule must not fire; `PlantedFixtureLint` enforces that
and the key's rule IDs, `catalogue.json` is the complete fixture list by family (all implemented), and
`PlantedArmTests` runs each variant through the real binary. `catalogue.json` and the README's counts and
fixture tables are generated by `PlantedCatalogueGenerator` from the keys plus `catalogue-source.json` (order,
notes, planned entries, the unreachable and expected-disabled rules, the README's short phrases);
`PlantedCatalogueDocumentTests` compares both byte for byte. A `known_gap` lists the exact `PlantedCheck`
lines it excuses (`PlantedCheck.triage`); everything else in that key is still checked. A new fixture needs its
directory, an entry in `catalogue-source.json`, a regeneration, and a run; property fixtures pin
swift-property-based 2.0.1 with a committed `Package.resolved` and carry the `network` gate.

The conformance spec (§11.4) is `docs/conformance-spec.md`: its tables are the source, one scenario per rule (firing and
quiet), class, outcome and capability flag, each naming a planted variant or why there is none. `ConformanceSpecTests`
reads them, so a new rule, class, outcome or flag needs a row, and a changed fixture key may need its row changed. The
draft contract with the metrics tool (SW-30, OQ-15) is `docs/metrics-provider-contract.md`; its schemas are
`docs/schema/metrics-provider-*.schema.json`, its example `docs/conformance/metrics-provider/`, held to both by
`MetricsProviderContractTests`.

The corpus tool (§13.3's random-sample arm, §16 M0, E107) is `TDReviewCorpus` plus the `corpus` executable, one file
per subcommand; its files and workflow are in `docs/corpus/README.md`. The frame is SwiftPackageIndex/PackageList
at a pinned commit screened through `gh` (`GitHubCLIHost`, behind the `CorpusHost` protocol the tests fake;
`FrameBuilder`, `PullRequestEnumerator` with `OrdinaryRules`); the split and the draw are pure SHA-256 ranks
(`SplitAssigner`, `RankHash`, `DrawSelector`, never a system RNG) of the frame, the committed `prs/` files and the
earlier draws in `ledger.json`, and `corpus draw --replay` checks the bytes (and the frame's digest: the frame is
frozen once a draw exists). `CorpusGit` (git with `LC_ALL=C`, no hooks, no prompts, https only, the `GIT_DIR` family
and configuration-injecting variables removed, the user's global and system config ignored) fetches and infers the
merge method (`MergeMethodInference`: the landed pair is primary; a rebase is matched by author, author time and
subject; a fast-forward lands on the default branch's commit before the push, never read as a squash); a
remote command is retried on a transient failure, and only the remote's own answer (`RemoteFailure`, `FetchRecord`) makes a commit missing: anything
else is `not-fetched` and `corpus fetch` exits 3 (#30); the Swift screen is `TDReviewSwiftProfile`'s public `SwiftStaticScreen` facade (empty
declarations, never runs a manifest); `BuildRecorder` runs `td-review pr --tier 0` serially and `BuildCauseClassifier`
gives each side a cause (each entry records the landed pair it ran on; `revid_commit` is the checkout's `HEAD`, and
the binary's `td-review rules` must match the checkout's). `CorpusCoding` encodes every JSON and JSON Lines file (sorted
keys, snake_case; callers order arrays as `docs/corpus/README.md` states, and `merge_parents` keeps parent order,
NFR-1); `RunSheet` writes and reads the TSV sheet (quoted cells as spreadsheets write them) and never carries matrix
output. An evaluation draw is built only with `--open` from a clean checkout and a committed draw directory, which
opens it in the ledger. Network code stays in `TDReviewCorpus`; nothing corpus-specific goes in TDReviewCore.
