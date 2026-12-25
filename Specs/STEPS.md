# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step
definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps
describe what a user sees (the cells, the finding, the settings, the code of a test), never how the tool is
built.

The step definitions are in `RevidSpecs/`, one file for each kind of feature: `RowSteps.swift` (`rules/`),
`RunSteps.swift` (`rules/whole_run`, `known_flaky`, `headline` and `repeats`), `ConfigSteps.swift` (`config/`) and
`ClassificationSteps.swift` (`classification/`). What a scenario builds up is in the `…World.swift` beside each. They use the public API of `RevidCore`
and `RevidSwiftProfile` only. `VocabularyTests` fails unless the phrases below are exactly those defined, each is
used by a feature, and each Then has a wrong result it fails on in the `…StepsTests.swift` beside it. It also fails on a
scenario with no Then, and on a table or doc string under a phrase that takes none (one that doesn't end in `:`).

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and
`{string}` (in double or single quotes, which the value leaves out). That is a subset of Cucumber Expressions:
`(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a
step's whole text, whatever its keyword (`And` continues the one before). A step two phrases match fails as
ambiguous.

## Steps the features use now

### Given

#### A test's row (`rules/`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given a {word} test` | The test's change class (§6.4), as the report names it: `new`, `modified-assertive`. | `ChangeClass(rawValue:)`. |
| `Given an {word} test` | The same, before a vowel: `an unchanged test`. | As above. |
| `Given the edit to its assertions is {word}` | Which way a `modified-assertive` test's assertions went: `stricter`, `looser`, `changed` or `unknown`. Needed for that class, and an error for any other. | `RowFacts.direction`. |
| `Given it is an XCTest test` | It runs under XCTest. Without this it is a Swift Testing test. | `MatrixRow.framework`. |
| `Given its inputs are random` | It is a property test, whose inputs differ from run to run. | The `randomised-inputs` flag. |
| `Given it is the only test that names the changed code` | Its code names a symbol the pull request changed (WL-1), and no other test's does. Without this or one of the next three steps the scenario has no links between tests and changes. | A `LinkageReport` with one hunk, linked to this row. |
| `Given another new test that names the same changed code fails without the change` | As above, with a second new test linked to the same hunk whose cells are R01 FAIL@A and R11 PASS. | A second row, judged in the same run. |
| `Given another new test that names the same changed code passes without the change` | The same, but its cells are R01 PASS and R11 PASS, so it demonstrates nothing (N3). | As above. |
| `Given two new tests with the same body name the same changed code` | A dropped test and two new copies of it, all naming the same changed code. revid can't tell which copy it became, so it matches none (D2). Each copy's R01 and R11 are the dropped test's R00 and R10. An error for any other class. | Two more rows, and a `possible-split` link to each. |
| `Given its compile errors name that code` | The errors that stop a dropped or silenced test from compiling on the new code name the changed code of the step before (E46). Needs R10 `DNC(unit)`. Without this the errors name no changed code. | `LinkageReport.diagnostics`. |
| `Given its only cell is {word} {word}` | The one cell the row has: `R11 PASS`. | `MatrixRow.cells`. |
| `Given its cells are {word} {word} and {word} {word}` | Two cells, each an arm and its result. | As above. |
| `Given its cells are {word} {word}, {word} {word} and {word} {word}` | Three. | As above. |
| `Given its cells are {word} {word}, {word} {word}, {word} {word} and {word} {word}` | Four. | As above. |
| `Given its {word} is {word} when every test runs` | R00 or R11 read differently in the run of every test than in the run of the selection that is compared with R10 or R01 (EX-6). The cells step gives the selection's result, and the report prints both: `FAIL@A (full run: PASS)`. | `ArmCell.fullRunCell`. |
| `Given the run is at tier {int}` | Which arms run (§6.6). Without this it is tier 2, all four. In a whole run it comes before the tests. | `FindingsContext.tier`. |
| `Given the pull request changes only tests` | No production code changed (E47), so no test can name changed code. Without this the pull request may have changed some. | One changed path, of class `test`, in `FindingsContext.changedPaths`. |
| `Given the base revision does not build` | R00's own build failed, so its cell is `DNC(target)` and the base is broken (EX-13). revid then runs neither R01 nor R10 (E30), so a scenario leaves those cells out. | The `ArmResult` of R00 is `buildFailed`, and those of R01 and R10 are `notRun`. |
| `Given the head revision does not build` | R11's own build failed, so every cell on the new code, R11 and R10, is `DNC(target)` (E100). In a whole run the error is in the first production file the pull request changes. If it changes none, the headline says `the workspace did not build after repair`. | The `ArmResult`s of R11 and R10 are `buildFailed`. |

A cell's result is written as the report prints it (§6.5): `PASS`, `XPASS`, `FAIL@A` (at an assertion),
`FAIL(setup)`, `FAIL(outside)`, `ERROR`, `CRASH`, `TIMEOUT`, `SKIPPED`, `XFAIL`, `DNC(unit)`, `DNC(collateral)`,
`DNC(target)`, `HARNESS-INCOMPATIBLE(overlay)`, `NOT-RUN`, `UNATTRIBUTED`, `CANCELLED`, `INFRA`, `FLAKY(2/3)` or
`UNCONFIRMED`. The report's tables shorten `DNC(unit)` to `DNC`; its JSON doesn't. No rule reads the `overlay` or
the `2/3`, so they stand for any reason and any counts.

A scenario gives every cell its class reads at its tier and no other, or fails: revid would judge a cell left out
as one that did not run, and the reader would not see it.

#### A whole run (`rules/whole_run`, `known_flaky`, `headline` and `repeats`)

The run is at tier 2, and every arm built, unless a step above says otherwise. Of those steps, only the
tier and the two builds apply to a whole run. No test here names the changed code (WL-1), so N3 and X3 stay at their
lower level, and X1 never reads X1r. The run's known-flaky list is the `.revid.yml`'s, from the configuration steps
below, and empty without one. Judging reads no other setting, so a file that has one fails.

| Phrase | Means | Step definition |
|---|---|---|
| `Given the pull request changes {word}` | One changed file, by its path in the package. A scenario can have several. What kind of file it is comes from the path, by SwiftPM's conventions (IN-6). Production code is under `Sources/<module>`. | A `ChangedPath` classified by `SwiftPathClassifier`, and one changed hunk for a production file. |
| `Given the tests are:` and a table with `test`, then `class`, `framework`, `R00`, `R10`, `R01`, `R11` and `test at base` | Every test of the run: its target, suite and name, its change class, and its cells, each as it is before revid runs any again to check a difference (EX-5). `FLAKY(2/3)` is the exception: it is what several runs of a cell gave. `framework` is `xctest` or `swift-testing`, which it is when left empty. `test at base` is the name a renamed test had in the base commit (ID-5). A cell the class doesn't read is left empty, and a column no test needs is left out. | One `MatrixRow` each. |
| `Given the modules each test target uses are:` and a table with `test target` and `modules` | The production modules each test target depends on, directly or through other targets. Needed when production code and a test's outcome both changed, as C4 reads it then. | `LinkageReport.moduleReach`. |
| `Given the targets can't be read from Package.swift` | The manifest computes its targets, and revid never runs one (D19, NFR-8), so the modules are unknown. | No `moduleReach`. |
| `Given a test process of {word} crashed while {word} and {word} ran, and neither crashes alone` | In that arm's run a process crashed with these two tests running, and each was rerun alone without crashing (EX-9). So both are `UNATTRIBUTED` in that arm. | An `UnreproducedCrash` on the arm. |
| `Given the runs after the first give:` and a table with `test`, `cell`, `second` and `third` | What a cell gives when revid runs it again (EX-5), so that it has three runs in all, the default. A cell that is run again and isn't in the table gives its first result each time. One that isn't run again can't be in it. | `RepetitionProtocol.combine`, as `revid pr` joins the runs. |
| `Given a test process of {word} crashed with no test running` | A process crashed between tests, or after the last one. | An `UnreproducedCrash` with no test. |

#### The configuration (`config/`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given the .revid.yml:` and a `"""yaml` doc string | The `.revid.yml` of the commit where the pull request branched off main, in the package directory. That commit is 3f1c2ab in every scenario, and the base commit unless the command line has `--base`. The other commits have the same file unless a step below says otherwise. | A commit in a throwaway git repository. Its real name is replaced by 3f1c2ab. |
| `Given no .revid.yml` | The base commit has none. | As above. |
| `Given the .revid.yml at head:` and a doc string | The pull request adds or changes the file: this is its last commit's. | A commit on the pull request's branch. |
| `Given no .revid.yml at head` | The pull request deletes the file. | As above. |
| `Given main has since changed the .revid.yml to:` and a doc string | A commit on main that the pull request's branch doesn't have: 9d04e6b. | A second commit on main. |
| `Given an uncommitted {word}:` and a doc string | A file in the package directory of the checkout, by name, whose text is in no commit: a new file, or an edit to `.revid.yml`. The checkout has the pull request's last commit, and revid is given `--head`, so it doesn't stop at the edit (D17). | A file on disk. |
| `Given the package is in {word}, and the repository root has its own .revid.yml:` and a doc string | The package is in a directory below the repository root. The root's file is the same in every commit. Without this the package is at the root. | `packagePrefix`, and a second file in each commit. |
| `Given the command line has {word} {word}` | An option and a value revid accepts for it: `--tier 0`, `--repeat 7`, `--watchdog 45`, `--base main`, or `--config ci.yml`, a file in the directory revid is run in, which is the package's. | `ResolvedConfig.CommandLine`; for `--base`, `RevisionSelection.resolve`; for `--config`, `ConfigLoader`'s `explicitPath`. |

#### Test files (`classification/`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given the test file at base:` and a `"""swift` doc string | Tests/LedgerTests/LedgerTests.swift in the base commit. Swift that doesn't parse fails the step. | Kept for the When. |
| `Given the test file at head:` and a `"""swift` doc string | The same file in the head commit. | As above. |
| `Given the test file, the same at base and head:` and a `"""swift` doc string | Both at once. | As above. |
| `Given the file {string} at base:` and a doc string | Another file of a test target, by its path under Tests/<target>: tests, a helper or a resource. There is no Package.swift in these scenarios, and every target counts as declared in both commits. Adding one would change it, and mark every test (D11). | As above. |
| `Given the file {string} at head:` and a doc string | The same at head. | As above. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the row is judged` | The rule table decides the row's findings, as at the end of `revid pr`. No test runs. | `FindingsEngine(table: .standard(), context:).evaluate(_:)`. |
| `When a row matches both {word} and {word}` | Two rules matched the same row, and one finding is picked (FI-1). For the pairs no real row can match. | `PrimarySelector.select(_:stoppedLevels:)`. |
| `When the run is judged` | The rule table decides the findings about the whole run, as at the end of `revid pr`. The base counts as broken when more than 20% of the tests that ran on it fail (EX-13). The cells revid runs again are first joined with their later runs (EX-5). No test runs. | As above, with every test of the scenario. |
| `When the configuration is read` | revid picks the file (E57) and checks it, then takes each setting from the command line, the file or the default, in that order. | `RevisionSelection.resolve`, `ConfigLoader.load`, `SwiftDeterminismControls.checkConfigured`, then `ResolvedConfig`. |
| `When the tests are classified` | Every test at base is compared with its match at head (CL-1). | `SwiftTestInventory.snapshots` and `ChangeClassifier`, on the files in memory instead of two commits. |

### Then

A table lists everything there is, in the order given below. One with a row too many, too few or out of order
fails. Its first column is fixed, the others may be left out (at least one stays), and any other column fails.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the primary finding is {word} at level {word}` | The finding the row is listed under, by its rule ID, and its level (§6.7). `gate` is a row that is Indeterminate because of a cell. | `RowVerdict.primaryFinding`. |
| `Then it reads {string}` | The primary finding in words: its ID and title, or `Indeterminate:` and the cell that settles nothing (FI-2). The report's table leaves `Indeterminate:` out, as its LEVEL column says it. | `Finding.longLabel`. |
| `Then the test is reported as:` and a table with `class`, then `direction`, `flags` or `changed code`, and one row | What the report says the test is after it is judged: its change class, which way its assertions went, the flags the JSON report gives it, and the changed code it names (WL-1), by file and lines. | The judged `MatrixRow`. |
| `Then the recorded findings are:` and a table with `rule`, then `level` or `note` | Every finding recorded for the row, the most severe first, and at one level by rule ID. | `RowVerdict.findings`; `note` is `Finding.annotations`. |
| `Then the tests' findings are:` and a table with `test`, then `finding`, `level`, `note` or `recorded` | Every test of the run, in the scenario's order, with its primary finding in words and that finding's level. `note` is what the report adds about the test, and `recorded` the rule of every finding recorded for it, in the order of the recorded findings above. | `RowVerdict`. |
| `Then the tests run again are:` and a table with `test` and `cells` | Every test revid runs again, in the scenario's order, and which of its cells (EX-5). | `MatrixBuilder.repeatRequests(_:)`. |
| `Then no test is run again` | It runs none again to check a difference. The reruns that find which test crashed (EX-9) aren't meant. | As above, empty. |
| `Then the run's findings are:` and a table with `rule`, then `level`, `title`, `evidence` or `tests` | Every finding about the run, in the order of the report's `Run:` line. `evidence` is what the report says the run showed, and `tests` the tests it rests on. | `FindingsReport.runFindings`. |
| `Then the run has no findings` | The report has no `Run:` line. | As above, empty. |
| `Then the headline says {string}` | One of the lines the report opens with (RP-2), word for word: how many tests change outcome, or what its `lead:` line says comes first. | `HeadlineRenderer.lines`. |
| `Then the provenance says {string}` | One line of the report's list of what the run did and left out (RP-1), word for word. | `FindingsProvenance.lines`. |
| `Then the settings are:` and a table with `setting`, then `value` or `source` | Every setting, by name, as `revid config --explain` prints them. | `ResolvedConfig.entries`, which must agree with the values a run uses. |
| `Then the setting {word} is {string}, from {string}` | One setting, its value and where it came from. | As above. |
| `Then revid refuses it at line {int}: {string}` | revid stops with this error, on this line of the file. | `ConfigError.line` and `.message`. |
| `Then the configuration comes from {string}` | The file the report's header names (RP-1), or that there is none. A file `--config` names reads as the scenario writes it. | `ConfigReport.file`. |
| `Then revid warns {string}` | The one warning revid gives on reading the configuration, word for word. | `ConfigLoader.Loaded.warnings`. |
| `Then revid gives no warning` | It gives none on reading the configuration. | As above, empty. |
| `Then revid stops with {string}` | revid stops with this error, word for word: the file, the line if it is known, and what is wrong. For a scenario about which file is at fault. | `ConfigError.description`. |
| `Then the change classes are:` and a table with `test`, then `class`, `test at base`, `direction`, `reason`, `marker`, `cause`, `flags` or `possible split` | Every test, by name, as `revid classify --format json` lists them (the text report groups them by class, D24). `test at base` is the name of the test it was matched with, its own if it was dropped, and empty if it is new, `reason` is why an assertion edit has its direction, `marker` what silences the test, `cause` the support file that changed, or the file of a declaration the test now reaches or no longer reaches, and its kind, and `flags` what else the report notes about it, such as `folded-helper`. `possible split` lists the tests it might be in the other commit, when several have its body (D2), or several in its file have its name (ID-3). | `ClassifiedRow`. |

### Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue; once it passes, the test fails at the scenario's line, saying to take the tag off. |

Any other tag is a note for the reader, and changes nothing.
