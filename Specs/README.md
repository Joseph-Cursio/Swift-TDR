# Specs: living documentation

What TD-Review does, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong.
Each scenario gives a small example (one test's results in the four runs, a `.td-review.yml`, a pull request's files) and
says exactly what TD-Review makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `TDReviewSpecs` target, run against
`TDReviewCore` and `TDReviewSwiftProfile`, and one with `When the command` runs the built `td-review` in a git repository of its
own. No scenario builds a package or runs a package's tests: the cells are given, and what is shown is what TD-Review
concludes from them. Where `td-review pr` itself runs, a stand-in for the `swift` command gives the results. A file that
doesn't parse fails the run, naming its file and line, rather than being left out.

[What you can do with TD-Review, and what is missing](OUTCOMES.md) groups the features by what they are for, and says what
to work on next.

## Running them

```bash
swift test --filter '^TDReviewSpecs\.'      # the scenarios, and the tests of their steps
```

Each scenario's test case is named by its file, line and name; an outline's line is its example row's. A failure
says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in
the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, and so does a
scenario with no steps.

## Layout

```
Specs/
  README.md          this file
  OUTCOMES.md        what the features let someone do, and what is missing
  STEPS.md           the step vocabulary: every phrase a feature may use, and what it does
  Features/
    rules/           what the rule table makes of one test's results, or of a whole run's (§7.7)
    config/          the .td-review.yml file and the command line (CF-1 to CF-3)
    classification/  what kind of edit a test got (§6.4)
    report/          what the report says of a pull request, in the terminal and as a comment (§9)
    command/         the td-review command: what it compares, its exit codes, and what it leaves behind
  TDReviewSpecs/     the test target: the step definitions, their own tests, and the tests that run every feature
```

Codes in brackets, such as CL-8, are entries in the [design document](../docs/TDR%20PRD%20v1.0.md) or in the decision
records beside it. Letters such as U and S are groups of rules in [docs/rules.md](../docs/rules.md).

| Feature | Says |
|---|---|
| [rules/unchanged](Features/rules/unchanged.feature) | What becomes of a test the pull request did not edit: the U and S rules |
| [rules/new_and_modified](Features/rules/new_and_modified.feature) | What becomes of one it added or edited: the N and M rules |
| [rules/dropped_and_silenced](Features/rules/dropped_and_silenced.feature) | What becomes of one it removed or silenced: the X rules |
| [rules/classifier_contradiction](Features/rules/classifier_contradiction.feature) | What becomes of an edit that looked structural when the results show it wasn't (CL-8) |
| [rules/primary_finding](Features/rules/primary_finding.feature) | Which finding a row is listed under when several rules match, or one can't be decided (FI-1) |
| [rules/whole_run](Features/rules/whole_run.feature) | What TD-Review says about the run as a whole: C2, C3, C4 and CR1 |
| [rules/known_flaky](Features/rules/known_flaky.feature) | What becomes of a test the repository lists as known flaky (CF-2) |
| [rules/headline](Features/rules/headline.feature) | What the report's first lines count: changed outcomes, held tests, what new tests show, and what to read first (RP-2) |
| [rules/repeats](Features/rules/repeats.feature) | Which results TD-Review runs again, and when one is `FLAKY` (EX-5) |
| [rules/shared_test_code](Features/rules/shared_test_code.feature) | What becomes of tests when a helper, a mock or a trait they share is edited: the S rules on real code (CL-2) |
| [rules/expected_values](Features/rules/expected_values.feature) | How a new expected value reads, wherever the test keeps it: in its body, in a snapshot or in a list of cases |
| [rules/known_issues](Features/rules/known_issues.feature) | What becomes of a test that expects a failure with `withKnownIssue` |
| [rules/does_not_compile](Features/rules/does_not_compile.feature) | What becomes of tests that don't compile with the other commit's code, and of the others in their file (EX-4) |
| [config/td_review_yml](Features/config/td_review_yml.feature) | The keys of `.td-review.yml`, what wins over what, and what TD-Review refuses |
| [config/which_file](Features/config/which_file.feature) | Which commit's `.td-review.yml` is read, and what `--config` does (E57) |
| [classification/change_classes](Features/classification/change_classes.feature) | What makes a test unchanged, modified, new, dropped, silenced or support-affected |
| [classification/matching](Features/classification/matching.feature) | Which test at head is which at base: renames, moves and copies (ID-5) |
| [classification/silencing](Features/classification/silencing.feature) | When a test counts as silenced: skips, retry loops, `#if`, and tests the runner no longer finds (SW-15) |
| [classification/assertion_helpers](Features/classification/assertion_helpers.feature) | When an edit to a helper that asserts counts as an edit to the tests that call it (E106) |
| [classification/test_cases](Features/classification/test_cases.feature) | What the report says when a test with arguments gains or loses cases (ID-4) |
| [report/where_to_look](Features/report/where_to_look.feature) | Which changed code to look at first, and which tests name it (WL-4) |
| [report/evidence](Features/report/evidence.feature) | What the report shows of a failed test and of an edited one, why it was flagged, what the labels mean, and what only the JSON or `td-review classify` says (NO-2, FI-6) |
| [report/red_at_head](Features/report/red_at_head.feature) | How loudly the report speaks of a test that fails on the new code, when the code isn't what broke it |
| [report/nothing_compared](Features/report/nothing_compared.feature) | What the report says when there is nothing to compare: a commit doesn't build, too many tests failed before, or a commit couldn't be run (EX-13, E153) |
| [report/comment](Features/report/comment.feature) | What the comment for GitHub adds to the report, and how it treats a test's name (RP-4) |
| [report/timing](Features/report/timing.feature) | How long each part of a run took, and how that compares with an ordinary build and test (E94) |
| [command/what_is_compared](Features/command/what_is_compared.feature) | Which two commits TD-Review compares, with and without `--base` (IN-1) |
| [command/several_packages](Features/command/several_packages.feature) | What TD-Review says of a pull request in a repository whose packages use each other (IN-6) |
| [command/changed_files](Features/command/changed_files.feature) | What TD-Review takes each changed file for: production code, a test, a resource or neither (IN-6) |
| [command/data_files](Features/command/data_files.feature) | When a table or document that tests read goes with the tests, and what `snapshots` in `.td-review.yml` is for (CF-1) |
| [command/checkout](Features/command/checkout.feature) | What becomes of work you haven't committed, and that TD-Review leaves your checkout alone (IN-3) |
| [command/inventory](Features/command/inventory.feature) | The list of a package's tests, and the names TD-Review knows them by (ID-1) |
| [command/exit_codes](Features/command/exit_codes.feature) | What a script can tell from the exit code (RP-8) |
| [command/interruption](Features/command/interruption.feature) | What a run leaves behind when it is stopped, and when it ends by itself (NFR-7) |
| [command/progress](Features/command/progress.feature) | What a run says on standard error while you wait (E156) |
| [command/what_the_code_can_see](Features/command/what_the_code_can_see.feature) | Which variables of your shell reach the pull request's code, and the warning before it runs (NFR-9, NFR-13) |

Four rules have no scenario yet: C1a, C1b and C5 need coverage, which M1 doesn't collect (§16), and no combination of
cells reaches Z1 today ([docs/rules.md](../docs/rules.md)). `RuleCoverageTests` keeps that list: it fails when a rule
is on neither side, or on both.

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package
with no dependencies of its own, which only the `TDReviewSpecs` target uses. It reads English keywords only, and its
step phrases are a subset of Cucumber Expressions ([STEPS.md](STEPS.md) says which). It is stricter than Cucumber
wherever a slip would let a scenario pass having checked nothing: a scenario with no steps fails, an outline needs
at least one example row, and a line that looks like a step or keyword written wrongly is a parse error.

## Reading a feature

- The four cells are R00 (old code, old test), R01 (old code, new test), R10 (new code, old test) and R11 (new
  code, new test), and a cell's result is written as the report prints it. `FAIL@A` is a failure at an assertion,
  and `DNC(unit)`, which the report's tables shorten to `DNC`, a test whose own code, or a helper it uses, did not
  compile against that code. [STEPS.md](STEPS.md) lists the results.
- A `Rule:` groups the scenarios that show one rule of behaviour. It is not a rule of the rule table; those are
  named by ID, such as U2, and [docs/rules.md](../docs/rules.md) has them all.
- A comment above a scenario gives the reason behind it, with the requirement or decision that says so.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. Its comment
  says what the question is. It runs like any other.
- `@wip` marks a scenario that isn't expected to pass yet. Its failure is recorded as a known issue, and once it
  passes the test fails at the scenario's line, saying to take the tag off.
- Both need a full link to their issue in a comment just above the tag. `OpenScenarioTests` fails for one that has
  none.

The specification is [docs/TDR PRD v1.0.md](../docs/TDR%20PRD%20v1.0.md), which says why each rule exists. These
features say what TD-Review does, and where the two differ, one of them is wrong. `swift run doc-lint` checks that the
requirements, decisions and sections named here and in the features exist.
