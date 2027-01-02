# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step
definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps
describe what a user sees (the cells, the finding, the settings, the code of a test), never how the tool is
built.

The step definitions are in `TDReviewSpecs/`, one file for each kind of feature: `RowSteps.swift` (`rules/`),
`RunSteps.swift` (`rules/whole_run`, `known_flaky`, `headline` and `repeats`), `ConfigSteps.swift` (`config/`),
`ClassificationSteps.swift` (`classification/`), `PullRequestSteps.swift` (a pull request's own files, for `report/` and
`command/`), `ReportSteps.swift` (`report/`), `CommandSteps.swift` (`command/`) and `EnvironmentSteps.swift`
(`command/what_the_code_can_see`). What a scenario builds up is in the
`…World.swift` beside each. They use the public API of `TDReviewCore` and `TDReviewSwiftProfile` only, and those of
`command/` run the built `td-review`. `VocabularyTests` fails unless the phrases below are exactly those defined, each is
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
| `Given two new tests with the same body name the same changed code` | A dropped test and two new copies of it, all naming the same changed code. TD-Review can't tell which copy it became, so it matches none (D2). Each copy's R01 and R11 are the dropped test's R00 and R10. An error for any other class. | Two more rows, and a `possible-split` link to each. |
| `Given its whole test target was removed` | The new code no longer has the test target that held a dropped or silenced test (E155). An error for any other class. Without this the target is still there. | `FindingsContext.headTestModules`. |
| `Given its compile errors name that code` | The errors that stop a dropped or silenced test from compiling on the new code name the changed code of the step before (E46). Needs R10 `DNC(unit)`. Without this the errors name no changed code. | `LinkageReport.diagnostics`. |
| `Given its only cell is {word} {word}` | The one cell the row has: `R11 PASS`. | `MatrixRow.cells`. |
| `Given its cells are {word} {word} and {word} {word}` | Two cells, each an arm and its result. | As above. |
| `Given its cells are {word} {word}, {word} {word} and {word} {word}` | Three. | As above. |
| `Given its cells are {word} {word}, {word} {word}, {word} {word} and {word} {word}` | Four. | As above. |
| `Given its {word} is {word} when every test runs` | R00 or R11 read differently in the run of every test than in the run of the selection that is compared with R10 or R01 (EX-6). The cells step gives the selection's result, and the report prints both: `FAIL@A (full run: PASS)`. | `ArmCell.fullRunCell`. |
| `Given the run is at tier {int}` | Which arms run (§6.6). Without this it is tier 2, all four. In a whole run it comes before the tests. | `FindingsContext.tier`. |
| `Given the pull request changes only tests` | No production code changed (E47), so no test can name changed code. Without this the pull request may have changed some. | One changed path, of class `test`, in `FindingsContext.changedPaths`. |
| `Given the base revision does not build` | R00's own build failed, so its cell is `DNC(target)` and the base is broken (EX-13). TD-Review then runs neither R01 nor R10 (E30), so a scenario leaves those cells out. | The `ArmResult` of R00 is `buildFailed`, and those of R01 and R10 are `notRun`. |
| `Given the head revision does not build` | R11's own build failed, so every cell on the new code, R11 and R10, is `DNC(target)` (E100). In a whole run the error is in the first production file the pull request changes. If it changes none, the headline says `the workspace did not build after repair`. | The `ArmResult`s of R11 and R10 are `buildFailed`. |

A cell's result is written as the report prints it (§6.5): `PASS`, `XPASS`, `FAIL@A` (at an assertion),
`FAIL(setup)`, `FAIL(outside)`, `ERROR`, `CRASH`, `TIMEOUT`, `SKIPPED`, `XFAIL`, `DNC(unit)`, `DNC(collateral)`,
`DNC(target)`, `HARNESS-INCOMPATIBLE(overlay)`, `NOT-RUN`, `UNATTRIBUTED`, `CANCELLED`, `INFRA`, `FLAKY(2/3)` or
`UNCONFIRMED`. The report's tables shorten `DNC(unit)` to `DNC`; its JSON doesn't. No rule reads the `overlay` or
the `2/3`, so they stand for any reason and any counts.

A scenario gives every cell its class reads at its tier and no other, or fails: TD-Review would judge a cell left out
as one that did not run, and the reader would not see it.

#### A whole run (`rules/whole_run`, `known_flaky`, `headline` and `repeats`)

The run is at tier 2, and every arm built, unless a step above says otherwise. Of those steps, only the
tier and the two builds apply to a whole run. No test here names the changed code (WL-1), so N3 and X3 stay at their
lower level, and X1 never reads X1r. The run's known-flaky list is the `.td-review.yml`'s, from the configuration steps
below, and empty without one. Judging reads no other setting, so a file that has one fails.

| Phrase | Means | Step definition |
|---|---|---|
| `Given the pull request changes {word}` | One changed file, by its path in the package. A scenario can have several. What kind of file it is comes from the path, by SwiftPM's conventions (IN-6). Production code is under `Sources/<module>`. | A `ChangedPath` classified by `SwiftPathClassifier`, and one changed hunk for a production file. |
| `Given the tests are:` and a table with `test`, then `class`, `framework`, `R00`, `R10`, `R01`, `R11` and `test at base` | Every test of the run: its target, suite and name, its change class, and its cells, each as it is before TD-Review runs any again to check a difference (EX-5). `FLAKY(2/3)` is the exception: it is what several runs of a cell gave. `framework` is `xctest` or `swift-testing`, which it is when left empty. `test at base` is the name a renamed test had in the base commit (ID-5). A cell the class doesn't read is left empty, and a column no test needs is left out. | One `MatrixRow` each. |
| `Given the modules each test target uses are:` and a table with `test target` and `modules` | The production modules each test target depends on, directly or through other targets. Needed when production code and a test's outcome both changed, as C4 reads it then. | `LinkageReport.moduleReach`. |
| `Given the targets can't be read from Package.swift` | The manifest computes its targets, and TD-Review never runs one (D19, NFR-8), so the modules are unknown. | No `moduleReach`. |
| `Given a test process of {word} crashed while {word} and {word} ran, and neither crashes alone` | In that arm's run a process crashed with these two tests running, and each was rerun alone without crashing (EX-9). So both are `UNATTRIBUTED` in that arm. | An `UnreproducedCrash` on the arm. |
| `Given the runs after the first give:` and a table with `test`, `cell`, `second` and `third` | What a cell gives when TD-Review runs it again (EX-5), so that it has three runs in all, the default. A cell that is run again and isn't in the table gives its first result each time. One that isn't run again can't be in it. | `RepetitionProtocol.combine`, as `td-review pr` joins the runs. |
| `Given a test process of {word} crashed with no test running` | A process crashed between tests, or after the last one. | An `UnreproducedCrash` with no test. |

#### The configuration (`config/`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given the .td-review.yml:` and a `"""yaml` doc string | The `.td-review.yml` of the commit where the pull request branched off main, in the package directory. That commit is 3f1c2ab in every scenario, and the base commit unless the command line has `--base`. The other commits have the same file unless a step below says otherwise. | A commit in a throwaway git repository. Its real name is replaced by 3f1c2ab. |
| `Given no .td-review.yml` | The base commit has none. | As above. |
| `Given the .td-review.yml at head:` and a doc string | The pull request adds or changes the file: this is its last commit's. | A commit on the pull request's branch. |
| `Given no .td-review.yml at head` | The pull request deletes the file. | As above. |
| `Given main has since changed the .td-review.yml to:` and a doc string | A commit on main that the pull request's branch doesn't have: 9d04e6b. | A second commit on main. |
| `Given a .revid.yml, as the file was called before:` and a doc string | Every commit has a settings file with the name it had while the tool was called revid (E150). | `ConfigLoader.formerFileName`. |
| `Given an uncommitted {word}:` and a doc string | A file in the package directory of the checkout, by name, whose text is in no commit: a new file, or an edit to `.td-review.yml`. The checkout has the pull request's last commit, and TD-Review is given `--head`, so it doesn't stop at the edit (D17). | A file on disk. |
| `Given the package is in {word}, and the repository root has its own .td-review.yml:` and a doc string | The package is in a directory below the repository root. The root's file is the same in every commit. Without this the package is at the root. | `packagePrefix`, and a second file in each commit. |
| `Given the command line has {word} {word}` | An option and a value TD-Review accepts for it: `--tier 0`, `--repeat 7`, `--watchdog 45`, `--base main`, or `--config ci.yml`, a file in the directory TD-Review is run in, which is the package's. | `ResolvedConfig.CommandLine`; for `--base`, `RevisionSelection.resolve`; for `--config`, `ConfigLoader`'s `explicitPath`. |

#### Test files (`classification/`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given the test file at base:` and a `"""swift` doc string | Tests/LedgerTests/LedgerTests.swift in the base commit. Swift that doesn't parse fails the step. | Kept for the When. |
| `Given the test file at head:` and a `"""swift` doc string | The same file in the head commit. | As above. |
| `Given the test file, the same at base and head:` and a `"""swift` doc string | Both at once. | As above. |
| `Given the file {string} at base:` and a doc string | Another file of a test target, by its path under Tests/<target>: tests, a helper or a resource. There is no Package.swift in these scenarios, and every target counts as declared in both commits. Adding one would change it, and mark every test (D11). | As above. |
| `Given the file {string} at head:` and a doc string | The same at head. | As above. |

#### A pull request's own files (`report/`, `command/`, and the features of `rules/` and `classification/` that judge one)

The files are commits of a real git repository, made for the scenario and removed after it. Every path is from the
repository's root and has no space: `Sources/Ledger/Ledger.swift`. Swift that doesn't parse fails the step. A package
the scenario gives no `Package.swift` has a usual one, with the library `Ledger` and its tests `LedgerTests`, so a
scenario with other targets gives its own. Any file will do: a resource, a script, `.td-review.yml`, or Swift that belongs
to no target.

In all TD-Review prints, the base commit is called 3f1c2ab, the pull request's last commit 7a44e10 and a later commit on
main 9d04e6b, as their real names depend on what is in them. The repository is `/work/Ledger` and the temporary
directory `/tmp`. The pull request's branch is `pull-request`, and it is checked out. If its files are the base's, it
has no commit of its own.

| Phrase | Means | Step definition |
|---|---|---|
| `Given {word} at base is:` and a doc string | A file in the commit where the branch left main. | `git fast-import` when a When step needs the repository. |
| `Given {word} at head is:` and a doc string | A file in the pull request's last commit. A file given at base only is one the pull request deletes. | As above. |
| `Given {word}, the same at base and head, is:` and a doc string | Both at once: a file the pull request doesn't change. | As above. |
| `Given {word} on main is now:` and a doc string | Main has moved on: a colleague's later commit there adds the file, or changes it. The branch doesn't have it. | As above. |
| `Given the package is in {word}` | The package's folder, such as `Packages/Ledger`, for a repository with several. The command is run there. Paths stay the repository's: `Packages/Ledger/Sources/Ledger/Ledger.swift`. | As above. |
| `Given the main branch is called {word}` | Another name than `main`. | As above. |
| `Given the checkout is a clone with one commit only` | The clone an automatic check on a server often starts with: the pull request's last commit, no other, and no main. For a command, as there is nothing to judge. | `git clone --depth 1`. |
| `Given origin is a fork that is behind, and the branch was made from upstream's main` | `origin` is the author's fork, whose main is still the base commit. `upstream` is the project, whose main has what a step above gives `on main`. The branch starts there and follows it, so its files at head have main's changes too. | Remote branches in the repository. Nothing is fetched. |
| `Given the checkout has an edited {word}:` and a doc string | A file of the last commit, with another text on disk. For a command: only commits are judged. | Written to the checkout. |
| `Given the checkout has a staged {word}:` and a doc string | The same, or a new file, after `git add`. | And `git add`. |
| `Given the checkout has an untracked {word}:` and a doc string | A new file nobody has added to git. | Written to the checkout. |
| `Given the tests give:` and a table with `test`, then `R00`, `R01`, `R10` or `R11` | What each test gives in each cell. To judge a pull request, every test of both commits has a row, by the name the report prints, and exactly the cells its change class is read by. A cell left out is empty. For a command only `PASS` and `FAIL@A` will do, and a test without a row passes. A test whose results differ is run again and gives the same each time, so the report says `3 runs agree`. A `FLAKY(2/3)` cell is given as such. | Kept for the When. |
| `Given the failures are:` and a table with `test`, `cell` and `message`, then `detail` or `place` | What the test framework says of a cell that isn't a `PASS`, given before: `Expectation failed: total([1, 2]) == 3`, and as `detail` the line below it, such as the values. `place` is `Tests/LedgerTests/LedgerTests.swift:7:9`. Two rows for a cell are two failures. A command's tests fail once, at their first `#expect`, so `place` is left out. | `IssueEvidence`. |

#### How long a run took (`report/timing`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given the arms took, in seconds:` and a table with `arm`, then `build`, `tests` or `repeats` | How long each arm took to build once, to run its tests once, and to run some again. An empty cell didn't happen. | `ArmTiming`. |
| `Given the whole run took {int} seconds` | From start to end. What the arms don't explain, the report calls `other`. | `RunTiming`. |
| `Given the whole run took {int} seconds, {int} of them asleep` | The same, and the computer slept for part of it. | `RunTiming.suspendedSeconds`. |

#### The command (`command/`)

| Phrase | Means | Step definition |
|---|---|---|
| `Given the shell has the variable {word} with the value {string}` | An environment variable of the shell the command is typed in, by its name: `GITHUB_TOKEN`. | `TDReviewCommand`'s environment. |
| `Given the tests start a process that detaches itself` | Each run of the tests starts a server that puts itself in the background, in a session of its own (`setsid`). It ends by itself after two minutes, or with the scenario. | The stand-in `swift` starts it, see below. |
| `Given the command {string} was killed while it {word}` | An earlier command in the same shell, which got `SIGKILL` (`kill -9`) while it `builds` or `tests`. What it started goes on, for two minutes at most. It runs together with the command of the When step, right before it. | `TDReviewCommand` and `StandInSwift`. |
| `Given the command {string} has run` | An earlier command in the same shell, which ended by itself. | As above. |
| `Given TD-Review's folder in the temporary directory is a link to the package` | `td-review-arms`, where every run has its folder, leads to the scenario's checkout. | A symbolic link, made before the first command. |

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When the pull request is judged` | What `td-review pr` does with these commits, but the cells are given and nothing is built or run. The report above `Provenance:` is the one the command would print. The provenance leaves out what only a run knows, such as the machine. Of the steps before, the tier, the two builds and the command line's options (`--tier`, `--repeat`, `--base main`, `--config`) apply. A build that fails names the first production file the pull request changes. | `PullRequestJudge`: `SwiftClassification.analyze`, `SwiftLinkage.build`, `MatrixBuilder` and `FindingsEngine`. |
| `When the time is written down` | The last lines of the report, for the times given. | `TimingRenderer.lines`. |
| `When the command is {string}` | The built `td-review`, typed in the package's folder. A shell reads the line, so `$(git stash create)` works. The first word is `td-review`, or `nohup` before it. Before `td-review clean`, a dry run must name the scenario's own temporary directory, so that no other run is touched. For `td-review pr`, a stand-in for `swift` is first on the `PATH`. It builds nothing: it says that a build worked (or not, after `the head revision does not build`), and writes the results of the tests it finds in the files, for tests in no suite, written `@Test func total()`. All that TD-Review does itself is real. Such a run takes 5 to 15 seconds, so use few. | `TDReviewCommand` and `StandInSwift`. |
| `When the command {string} is sent {word} while it {word}` | The same, but the stand-in stops and waits when TD-Review `compares` the commits, `builds` or `tests`. The command then gets the signal: `SIGINT` (Control-C), `SIGTERM` or `SIGHUP` (the terminal's window is closed), which goes to its whole process group and more than once, as from a real terminal. With `nohup` before `td-review`, the stand-in goes on half a second later, and the step fails if the tests didn't ignore `SIGHUP` too. The step ends when TD-Review has ended, and then ends all that was started, also when it fails. | As above. |
| `When the row is judged` | The rule table decides the row's findings, as at the end of `td-review pr`. No test runs. | `FindingsEngine(table: .standard(), context:).evaluate(_:)`. |
| `When a row matches both {word} and {word}` | Two rules matched the same row, and one finding is picked (FI-1). For the pairs no real row can match. | `PrimarySelector.select(_:stoppedLevels:)`. |
| `When the run is judged` | The rule table decides the findings about the whole run, as at the end of `td-review pr`. The base counts as broken when more than 20% of the tests that ran on it fail (EX-13). The cells TD-Review runs again are first joined with their later runs (EX-5). No test runs. | As above, with every test of the scenario. |
| `When the configuration is read` | TD-Review picks the file (E57) and checks it, then takes each setting from the command line, the file or the default, in that order. | `RevisionSelection.resolve`, `ConfigLoader.load`, `SwiftDeterminismControls.checkConfigured`, then `ResolvedConfig`. |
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
| `Then the tests' findings are:` and a table with `test`, then `finding`, `level`, `note` or `recorded` | Every test of the run, in the scenario's order (of a judged pull request, sorted by name), with its primary finding in words and that finding's level. `note` is what the report adds about the test, and `recorded` the rule of every finding recorded for it, in the order of the recorded findings above. | `RowVerdict`. |
| `Then the tests run again are:` and a table with `test` and `cells` | Every test TD-Review runs again, in the scenario's order, and which of its cells (EX-5). | `MatrixBuilder.repeatRequests(_:)`. |
| `Then no test is run again` | It runs none again to check a difference. The reruns that find which test crashed (EX-9) aren't meant. | As above, empty. |
| `Then the run's findings are:` and a table with `rule`, then `level`, `title`, `evidence` or `tests` | Every finding about the run, in the order of the report's `Run:` line. `evidence` is what the report says the run showed, and `tests` the tests it rests on. | `FindingsReport.runFindings`. |
| `Then the run has no findings` | The report has no `Run:` line. | As above, empty. |
| `Then the headline says {string}` | One of the lines the report opens with (RP-2), word for word: how many tests change outcome, or what its `lead:` line says comes first. | `HeadlineRenderer.lines`. |
| `Then the provenance says {string}` | One line of the report's list of what the run did and left out (RP-1), word for word. | `FindingsProvenance.lines`. |
| `Then the settings are:` and a table with `setting`, then `value` or `source` | Every setting, by name, as `td-review config --explain` prints them. | `ResolvedConfig.entries`, which must agree with the values a run uses. |
| `Then the setting {word} is {string}, from {string}` | One setting, its value and where it came from. | As above. |
| `Then TD-Review refuses it at line {int}: {string}` | TD-Review stops with this error, on this line of the file. | `ConfigError.line` and `.message`. |
| `Then the configuration comes from {string}` | The file the report's header names (RP-1), or that there is none. A file `--config` names reads as the scenario writes it. | `ConfigReport.file`. |
| `Then TD-Review warns {string}` | The one warning TD-Review gives on reading the configuration, word for word. | `ConfigLoader.Loaded.warnings`. |
| `Then TD-Review gives the warnings:` and a text | Every warning TD-Review gives on reading the configuration, one a line, word for word and in this order. No test has run, so those about the known-flaky list name tests without results. | As above, and `KnownFlakyChangeRenderer.warnings`. |
| `Then TD-Review gives no warning` | It gives none on reading the configuration. | As above, empty. |
| `Then TD-Review stops with {string}` | TD-Review stops with this error, word for word: the file, the line if it is known, and what is wrong. For a scenario about which file is at fault. | `ConfigError.description`. |
| `Then the change classes are:` and a table with `test`, then `class`, `test at base`, `direction`, `reason`, `marker`, `cause`, `flags` or `possible split` | Every test of the files given, or of a judged pull request, by name, as `td-review classify --format json` lists them (the text report groups them by class, D24). `test at base` is the name of the test it was matched with, its own if it was dropped, and empty if it is new, `reason` is why an assertion edit has its direction, `marker` what silences the test, `cause` the support file that changed, or the file of a declaration the test now reaches or no longer reaches, and its kind, and `flags` what else the report notes about it, such as `folded-helper`. `possible split` lists the tests it might be in the other commit, when several have its body (D2), or several in its file have its name (ID-3). | `ClassifiedRow`. |
| `Then the report shows where to look:` and a doc string | All lines below the report's `WHERE TO LOOK`, with their indentation (WL-4). | `HunkViewRenderer.lines`. |
| `Then the {word} has the lines:` and a doc string | These whole lines, one after another, are in the `headline`, the `report` in the terminal, the `comment` for GitHub, the `JSON` or the `timing`, whose lines lose their two spaces here. The report, the comment and the JSON are without the timing. | `HeadlineRenderer`, `MatrixRenderer`, `MarkdownComment` or `TimingRenderer`. |
| `Then the {word} mentions {string}` | The text is somewhere in that part, also inside a line. | As above. |
| `Then the {word} does not mention {string}` | It is nowhere in it. For the `report`, not with `--all` either, which lists every test. | As above. |
| `Then in the {word}, {string} comes before {string}` | Both are in that part, and the first one first. | As above. |
| `Then the comment has no {string} outside code` | GitHub shows code as it is, so there a name can't notify anybody or bring HTML. | `MarkdownComment.render`, without its fences, backticks and `<code>`. |
| `Then it exits with {int}` | The command's exit code, or 128 and the signal's number if a signal ended it. | `TDReviewCommand`. |
| `Then it prints the lines:` and a doc string | These whole lines, one after another, are on standard output. | As above. |
| `Then it prints nothing but errors` | Nothing is on standard output. | As above. |
| `Then its errors have the lines:` and a doc string | These whole lines, one after another, are on standard error, where the warnings are too. | As above. |
| `Then it says step by step:` and a doc string | All the steps it names on standard error, one a line, in this order and without their times. | `RunStep`. |
| `Then it mentions {string}` | The text is somewhere in what it prints, on either. | As above. |
| `Then it does not mention {string}` | It is in neither. | As above. |
| `Then the checkout is as it was` | Every file of the repository has the text it had, in `.git` too, and there is no new one. | The files before and after. |
| `Then the builds and the tests get {word}` | Every build and every run of the tests that the command started had this variable, so the package's code can read it. Fails if there was no build or no run of the tests. | The names of the variables the stand-in `swift` was given. |
| `Then neither the builds nor the tests get {word}` | None of them had it. It is a variable the scenario's shell has. This says nothing of code that looks for it elsewhere, such as in TD-Review's own process. | As above. |
| `Then nothing it started is still running` | A second after the command ended, neither the stand-in nor what its tests started runs, those of an earlier command included. | Their process ids, with their commands. |
| `Then its folder in the temporary directory is gone` | The folder below `td-review-arms` where the run kept its copies of the code and its logs. Each scenario has a temporary directory of its own, so other runs' folders aren't touched. | The names in that folder. |
| `Then its folder in the temporary directory is still there` | It has one. | As above. |
| `Then the lock files of its builds are gone` | SwiftPM leaves files in `TMPDIR` for what it locks in a package, and the stand-in `swift` makes some like them, four for each of the run's two copies of the code. None is left. Fails if there was no build. | The paths the stand-in noted down. |

### Tags

| Tag | Means |
|---|---|
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue; once it passes, the test fails at the scenario's line, saying to take the tag off. |

Any other tag is a note for the reader, and changes nothing.
