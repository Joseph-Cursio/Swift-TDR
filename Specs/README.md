# Specs: living documentation

What revid does, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong.
Each scenario gives a small example (one test's four cells, a `.revid.yml`, a test file before and after) and says
exactly what revid makes of it.

**Status: executed by `swift test`.** Every scenario is a test case of the `RevidSpecs` target, run against
`RevidCore` and `RevidSwiftProfile`. No scenario builds a package or runs a test: the cells are given, and what is
shown is what revid concludes from them. A file that doesn't parse fails the run, naming its file and line, rather
than being left out.

## Running them

```bash
swift test --filter '^RevidSpecs\.'      # the scenarios, and the tests of their steps
```

Each scenario's test case is named by its file, line and name; an outline's line is its example row's. A failure
says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in
the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, and so does a
scenario with no steps.

## Layout

```
Specs/
  README.md          this file
  STEPS.md           the step vocabulary: every phrase a feature may use, and what it does
  Features/
    rules/           what the rule table makes of one test's results, or of a whole run's (§7.7)
    config/          the .revid.yml file and the command line (CF-1 to CF-3)
    classification/  what kind of edit a test got (§6.4)
  RevidSpecs/        the test target: the step definitions, their own tests, and the tests that run every feature
```

| Feature | Says |
|---|---|
| [rules/unchanged](Features/rules/unchanged.feature) | What becomes of a test the pull request did not edit: the U and S rules |
| [rules/new_and_modified](Features/rules/new_and_modified.feature) | What becomes of one it added or edited: the N and M rules |
| [rules/dropped_and_silenced](Features/rules/dropped_and_silenced.feature) | What becomes of one it removed or silenced: the X rules |
| [rules/classifier_contradiction](Features/rules/classifier_contradiction.feature) | What becomes of an edit that looked structural when the results show it wasn't (CL-8) |
| [rules/primary_finding](Features/rules/primary_finding.feature) | Which finding a row is listed under when several rules match, or one can't be decided (FI-1) |
| [rules/whole_run](Features/rules/whole_run.feature) | What revid says about the run as a whole: C2, C3, C4 and CR1 |
| [rules/known_flaky](Features/rules/known_flaky.feature) | What becomes of a test the repository lists as known flaky (CF-2) |
| [rules/headline](Features/rules/headline.feature) | What the report's first lines count: changed outcomes, held tests, what new tests show, and what to read first (RP-2) |
| [rules/repeats](Features/rules/repeats.feature) | Which results revid runs again, and when one is `FLAKY` (EX-5) |
| [config/revid_yml](Features/config/revid_yml.feature) | The keys of `.revid.yml`, what wins over what, and what revid refuses |
| [config/which_file](Features/config/which_file.feature) | Which commit's `.revid.yml` is read, and what `--config` does (E57) |
| [classification/change_classes](Features/classification/change_classes.feature) | What makes a test unchanged, modified, new, dropped, silenced or support-affected |
| [classification/matching](Features/classification/matching.feature) | Which test at head is which at base: renames, moves and copies (ID-5) |
| [classification/silencing](Features/classification/silencing.feature) | When a test counts as silenced: skips, retry loops, `#if`, and tests the runner no longer finds (SW-15) |
| [classification/assertion_helpers](Features/classification/assertion_helpers.feature) | When an edit to a helper that asserts counts as an edit to the tests that call it (E106) |

Four rules have no scenario yet: C1a, C1b and C5 need coverage, which M1 doesn't collect (§16), and no combination of
cells reaches Z1 today ([docs/rules.md](../docs/rules.md)). `RuleCoverageTests` keeps that list: it fails when a rule
is on neither side, or on both.

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package
with no dependencies of its own, which only the `RevidSpecs` target uses. It reads English keywords only, and its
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
features say what revid does, and where the two differ, one of them is wrong. `swift run doc-lint` checks that the
requirements, decisions and sections named here and in the features exist.
