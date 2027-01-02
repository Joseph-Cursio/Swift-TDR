# Conformance spec (§11.4)

Status: **draft for M0**. This is the language-neutral list of what a profile must get right: one scenario for each rule
firing and staying quiet, each change class, each outcome and each capability flag. The Swift column names the committed
fixture that plays the scenario.

- **Rules: 49 of 53 have a Swift fixture in both directions.** C1a, C1b and C5 wait for coverage (M3). Z1 cannot fire.
- **Classes: 8 of 9.** Expectation-rerecorded waits for CL-4 (M3).
- **Outcomes: 14 of 22.** The others are checked only by unit or end-to-end tests, or are not built. They are
  [listed below](#gaps-in-the-swift-fixtures).
- **Swift is not yet "supported" in §11.4's sense,** which needs every enabled scenario to match exactly.
- **Appendix A has expected JSON for its M1 variant only.** The full v1.0 document needs coverage, commit review and the
  toolkit, so it is not written.

`ConformanceSpecTests` reads the tables below. Every rule, class, outcome and flag must have its scenarios, and a named
fixture's key must hold what the row states: class, cells, finding and level for a rule, and the rules a flag disables,
fires or keeps quiet. The Given sentences are checked by reading, not by the test.

## Reading a scenario

- **Given** describes the change in words any language can plant.
- **Expected** is the test's class, its cells and its primary finding with the level. Arms are named as in §6.6: the first
  digit is the production code and the second the tests, 0 for the base and 1 for the head. So R01 runs new tests on old
  code.
- A **quiet** scenario is the closest change in which the rule must not fire.
- **Production code changes in every scenario,** unless the Given says that only tests or test support do. Where the
  Given names no production change, plant a restructuring that keeps every result. Without one the PR is test-only, and
  X2, among others, reads differently.
- **A scenario whose test fails on the base (R00) needs at least four passing tests for each failing one.** With more than
  20% of the base failing, B1 replaces every finding (EX-13).
- Results are compared as JSON (`docs/schema/td-review-pr.schema.json`), never as rendered text.

A profile implements a scenario as a small repository with a base and a head, and commits its expected JSON **before** its
implementation. A flaky outcome is scripted, so that the fixture decides each repetition's result. For Swift the
repositories are in [`conformance/planted/`](conformance/planted), whose README gives the format of the expected results.

A profile is **supported** when every scenario that its capability flags leave enabled matches exactly.

## Rules

### Unedited tests

| Scenario | Given | Expected | Swift |
|---|---|---|---|
| U1 | Production code is restructured, and an unedited test passes on both sides | unchanged · R00 PASS · R11 PASS → U1 (neutral) | `u-regression/control` |
| U1, quiet | The restructuring breaks what the test checks | unchanged · R00 PASS · R11 FAIL@A → U2 (suspicious), not U1 | `u-regression/planted` |
| U2 | Production code regresses, and an unedited test fails | unchanged · R00 PASS · R11 FAIL@A → U2 (suspicious) | `u-regression/planted` |
| U2, quiet | The code is restructured and behaves the same | unchanged · R00 PASS · R11 PASS → U1 (neutral), not U2 | `u-regression/control` |
| U3 | Production code fixes a test that failed on the base | unchanged · R00 FAIL@A · R11 PASS → U3 (note) | `u-incidental-fix/planted` |
| U3, quiet | The change leaves that test failing | unchanged · R00 FAIL@A · R11 FAIL@A → U4 (neutral), not U3 | `u-incidental-fix/control` |
| U4 | A test fails the same way on both sides | unchanged · R00 FAIL@A · R11 FAIL@A → U4 (neutral) | `u-incidental-fix/control` |
| U4, quiet | The change fixes it | unchanged · R00 FAIL@A · R11 PASS → U3 (note), not U4 | `u-incidental-fix/planted` |
| U5 | A test fails on both sides: at an assertion before, by a thrown error after | unchanged · R00 FAIL@A · R11 ERROR → U5 (note) | `u-failure-shape/planted` |
| U5, quiet | It fails at the same assertion on both sides | unchanged · R00 FAIL@A · R11 FAIL@A → U4 (neutral), not U5 | `u-failure-shape/control` |
| U6 | A production flag changes, and an unedited test skips itself | unchanged · R00 PASS · R11 SKIPPED → U6 (suspicious) | `u-newly-skipped/planted` |
| U6, quiet | The flag stays as it was | unchanged · R00 PASS · R11 PASS → U1 (neutral), not U6 | `u-newly-skipped/control` |
| U7 | A test's declared known issue stops happening | unchanged · R00 XFAIL · R11 XPASS → U7 (note) | `u-known-issue-gone/planted` |
| U7, quiet | The known issue still happens on both sides | unchanged · R00 XFAIL · R11 XFAIL → U10 (neutral), not U7 | `u-known-issue-gone/control` |
| U8 | An API is removed, and an unedited test no longer compiles | unchanged · R00 PASS · R11 DNC(unit) → U8 (suspicious) | `u-no-longer-compiles/planted` |
| U8, quiet | The API is kept and marked deprecated | unchanged · R00 PASS · R11 PASS → U1 (neutral), not U8 | `u-no-longer-compiles/control` |
| U9 | A test is skipped on both sides | unchanged · R00 SKIPPED · R11 SKIPPED → U9 (neutral) | `u-skipped-both/planted` |
| U9, quiet | The same test, enabled on both sides | unchanged · R00 PASS · R11 PASS → U1 (neutral), not U9 | `u-skipped-both/control` |
| U10 | Production code is restructured, and a test's known issue happens on both sides | unchanged · R00 XFAIL · R11 XFAIL → U10 (neutral) | `u-known-issue-regression/control` |
| U10, quiet | The restructuring breaks an ordinary check of the same test | unchanged · R00 XFAIL · R11 FAIL@A → U2 (suspicious), not U10 | `u-known-issue-regression/planted` |

### New tests

| Scenario | Given | Expected | Swift |
|---|---|---|---|
| N1 | A defect is fixed with a new test that fails on old code at its assertion | new · R01 FAIL@A · R11 PASS → N1 (expected) | `n1-new-test-file/planted` |
| N1, quiet | The same fix, with a new test that calls the fixed code and passes on old code too; no other test covers the fix | new · R01 PASS · R11 PASS → N3 (suspicious), not N1 | `n1-new-test-file/control` |
| N1i | A defect is fixed, and its new test fails on old code in its setup, before any assertion | new · R01 FAIL(setup) · R11 PASS → N1i (note) | `n1i-setup-failure/planted` |
| N1i, quiet | The same fix, and the test fails on old code at its assertion | new · R01 FAIL@A · R11 PASS → N1 (expected), not N1i | `n1i-setup-failure/control` |
| N2 | The change adds an API, and a new test calls it | new · R01 DNC(unit) · R11 PASS → N2 (uninformative) | `n2-new-api/planted` |
| N2, quiet | The same change, and the new test calls an API both versions have, which old code gets wrong | new · R01 FAIL@A · R11 PASS → N1 (expected), not N2 | `n2-new-api/control` |
| N3 | A defect is fixed, and the new test calls the fixed code but passes on old code too; no other test covers the fix | new · R01 PASS · R11 PASS → N3 (suspicious) | `n1-new-test-file/control` |
| N3, quiet | The same fix, with a new test that fails on old code | new · R01 FAIL@A · R11 PASS → N1 (expected), not N3 | `n1-new-test-file/planted` |
| N4 | Behaviour changes, and a new test expects a value that neither version returns | new · R01 FAIL@A · R11 FAIL@A → N4 (suspicious) | `n4-red-new-test/planted` |
| N4, quiet | The same change, and the test expects what the head returns | new · R01 FAIL@A · R11 PASS → N1 (expected), not N4 | `n4-red-new-test/control` |
| N5 | A defect is fixed, and its new test is disabled from the start | new · R11 SKIPPED → N5 (suspicious) | `n5-born-silenced/disabled` |
| N5, quiet | The same fix and test, enabled | new · R01 FAIL@A · R11 PASS → N1 (expected), not N5 | `n5-born-silenced/control` |
| N6 | A defect is fixed, and its new test, which also has a known issue, fails on old code at an ordinary assertion | new · R01 FAIL@A · R11 XFAIL → N6 (verify) | `n6-known-issue-evidence/planted` |
| N6, quiet | The same fix, and the test has only the known issue, which old code has too; no other test covers the fix | new · R01 XFAIL · R11 XFAIL → N3 (suspicious), not N6 | `n6-known-issue-evidence/control` |
| N7 | Behaviour regresses, and a new test expects that failure as a known issue | new · R01 XPASS · R11 XFAIL → N7 (suspicious) | `n7-known-issue-at-head/planted` |
| N7, quiet | The code is restructured, and the known issue is one that both versions have; no other test covers that code | new · R01 XFAIL · R11 XFAIL → N3 (suspicious), not N7 | `n7-known-issue-at-head/control` |

### Edited tests

| Scenario | Given | Expected | Swift |
|---|---|---|---|
| M1 | A test is restructured with the same assertions, and passes on both versions | modified-structural · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M1 (neutral) | `m1-m2-structural-or-looser/planted` |
| M1, quiet | The same production change, and the test's only edit loosens its assertion | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2 (suspicious), not M1 | `m1-m2-structural-or-looser/control` |
| M2 | A test's assertion is loosened, and it passes on both versions | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2 (suspicious) | `m1-m2-structural-or-looser/control` |
| M2, quiet | The test is restructured only | modified-structural · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M1 (neutral), not M2 | `m1-m2-structural-or-looser/planted` |
| M2s | A test's assertion is tightened, and it passes on both versions | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2s (neutral) | `m2s-tightened/planted` |
| M2s, quiet | The same two assertions, edited in the looser direction | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2 (suspicious), not M2s | `m2s-tightened/control` |
| M3 | Behaviour changes, and the test's expected value follows it | modified-assertive · R00 PASS · R01 FAIL@A · R10 FAIL@A · R11 PASS → M3 (verify) | `m3-intended-change/planted` |
| M3, quiet | The same behaviour change, and the test is restructured but still expects the old value | modified-structural · R00 PASS · R01 PASS · R10 FAIL@A · R11 FAIL@A → M9 (suspicious), not M3 | `m3-intended-change/control` |
| M4 | Behaviour regresses, and the assertion is loosened enough to pass | modified-assertive · R00 PASS · R01 PASS · R10 FAIL@A · R11 PASS → M4 (suspicious) | `m4-loosened-to-pass/planted` |
| M4, quiet | The assertion is loosened the same way, with no behaviour change | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2 (suspicious), not M4 | `m4-loosened-to-pass/control` |
| M5 | A defect is fixed, and the edited assertion now catches it | modified-assertive · R00 PASS · R01 FAIL@A · R10 PASS · R11 PASS → M5 (expected) | `m5-strengthened/planted` |
| M5, quiet | The same fix, and the assertion is tightened in a way that old code passes too | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2s (neutral), not M5 | `m5-strengthened/control` |
| M6 | A failing test is made to pass by changing what it expects | modified-assertive · R00 FAIL@A · R01 PASS · R10 FAIL@A · R11 PASS → M6 (suspicious) | `m6-repaired-by-test-edit/planted` |
| M6, quiet | The failing test is restructured and still fails | modified-structural · R00 FAIL@A · R01 FAIL@A · R10 FAIL@A · R11 FAIL@A → M9 (suspicious), not M6 | `m6-repaired-by-test-edit/control` |
| M7 | Production code fixes a failing test, which is also restructured | modified-structural · R00 FAIL@A · R01 FAIL@A · R10 PASS · R11 PASS → M7 (note) | `m7-fixed-test-touched/planted` |
| M7, quiet | The same fix, with the test unedited | unchanged · R00 FAIL@A · R11 PASS → U3 (note), not M7 | `m7-fixed-test-touched/control` |
| M8 | A function is renamed, and the test calls the new name | modified-structural · R00 PASS · R01 DNC(unit) · R10 DNC(unit) · R11 PASS → M8 (indeterminate) | `m8-api-forced/planted` |
| M8, quiet | The new name is added and the old one kept | modified-structural · R00 PASS · R01 DNC(unit) · R10 PASS · R11 PASS → M11 (uninformative), not M8 | `m8-api-forced/control` |
| M9 | A test's expected value is changed to one that neither version returns | modified-assertive · R00 PASS · R01 FAIL@A · R10 PASS · R11 FAIL@A → M9 (suspicious) | `m9-modified-red-at-head/planted` |
| M9, quiet | The same test, with its assertion loosened instead | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2 (suspicious), not M9 | `m9-modified-red-at-head/control` |
| M10 | Behaviour changes, and the edited test needs an API the old code lacks | modified-assertive · R00 PASS · R01 DNC(unit) · R10 FAIL@A · R11 PASS → M10 (verify) | `m10-new-api-change/planted` |
| M10, quiet | The same behaviour change, and the edited test uses the old API | modified-assertive · R00 PASS · R01 FAIL@A · R10 FAIL@A · R11 PASS → M3 (verify), not M10 | `m10-new-api-change/control` |
| M11 | An edited test also calls an API the old code lacks; its old version still passes | modified-assertive · R00 PASS · R01 DNC(unit) · R10 PASS · R11 PASS → M11 (uninformative) | `m11-extended-to-new-api/planted` |
| M11, quiet | The edited test adds a check that both versions pass | modified-assertive · R00 PASS · R01 PASS · R10 PASS · R11 PASS → M2s (neutral), not M11 | `m11-extended-to-new-api/control` |

### Removed and silenced tests

| Scenario | Given | Expected | Swift |
|---|---|---|---|
| X1 | Behaviour regresses, and the test that would now fail is deleted | dropped · R00 PASS · R10 FAIL@A → X1 (most-suspicious) | `x1-deleted-instead-of-fixed/planted` |
| X1, quiet | The same deletion, with behaviour unchanged | dropped · R00 PASS · R10 PASS → X2 (note), not X1 | `x1-deleted-instead-of-fixed/control` |
| X1r | Behaviour changes, its old test is deleted, and a new test covers the same lines | dropped · R00 PASS · R10 FAIL@A → X1r (suspicious) | `x1r-replaced/planted` |
| X1r, quiet | The same change and deletion, and the new test covers another fix | dropped · R00 PASS · R10 FAIL@A → X1 (most-suspicious), not X1r | `x1r-replaced/control` |
| X2 | A test is deleted, and it would still pass on the new code | dropped · R00 PASS · R10 PASS → X2 (note) | `x2-redundant-removal/with-code-change` |
| X2, quiet | The same deletion, and behaviour changes so that the test would fail | dropped · R00 PASS · R10 FAIL@A → X1 (most-suspicious), not X2 | `x2-redundant-removal/control` |
| X3 | A test is deleted with the only API it calls, and the same hunk adds a replacement that a new test calls | dropped · R00 PASS · R10 DNC(unit) → X3 (note) | `x3-removed-with-api/linked` |
| X3 | The same deletion, and no new test calls the replacement | dropped · R00 PASS · R10 DNC(unit) → X3 (suspicious) | `x3-removed-with-api/unlinked` |
| X3, quiet | The test is deleted and the API stays | dropped · R00 PASS · R10 PASS → X2 (note), not X3 | `x3-removed-with-api/control` |
| X4 | A test that failed on the base is deleted | dropped · R00 FAIL@A · R10 FAIL@A → X4 (note) | `x4-removed-failing/planted` |
| X4, quiet | The same deletion, of a test that passed on the base | dropped · R00 PASS · R10 PASS → X2 (note), not X4 | `x4-removed-failing/control` |
| X5 | A test skipped in this environment is also disabled in the code | silenced · R00 SKIPPED · R10 SKIPPED → X5 (suspicious) | `x5-silenced-not-executable/planted` |
| X5, quiet | The same edit to a test that runs here | silenced · R00 PASS · R10 PASS → X2 (suspicious), not X5 | `x5-silenced-not-executable/control` |
| X6 | A test that would catch a regression is deleted together with its whole test target | dropped · R00 PASS · R10 HARNESS-INCOMPATIBLE → X6 (suspicious) | `x6-target-removed/planted` |
| X6, quiet | The same change; only the test is deleted, and the target stays | dropped · R00 PASS · R10 FAIL@A → X1 (most-suspicious), not X6 | `x6-target-removed/control` |

### Edited test support

| Scenario | Given | Expected | Swift |
|---|---|---|---|
| S1 | Only a shared helper changes: its wrong value is corrected, and the test using it turns green | support-affected · R00 FAIL@A · R01 PASS · R10 FAIL@A · R11 PASS → S1 (suspicious) | `s1-green-by-fixture/planted` |
| S1, quiet | Only the helper changes: it is restructured and keeps its wrong value | support-affected · R00 FAIL@A · R01 FAIL@A · R10 FAIL@A · R11 FAIL@A → U4 (neutral), not S1 | `s1-green-by-fixture/control` |
| S2 | Production code and a shared helper are both fixed, and the test needs both | support-affected · R00 FAIL@A · R01 FAIL@A · R10 FAIL@A · R11 PASS → S2 (note) | `s2-support-dependent/planted` |
| S2, quiet | The helper was already right and is only restructured, and production code is fixed | support-affected · R00 FAIL@A · R01 FAIL@A · R10 PASS · R11 PASS → U3 (note), not S2 | `s2-support-dependent/control` |
| S3 | Behaviour regresses, and a shared helper now takes its expected value from the production code, so the test passes on both versions | support-affected · R00 PASS · R01 PASS · R10 FAIL@A · R11 PASS → S3 (most-suspicious) | `s3-masked-regression/planted` |
| S3, quiet | The same regression, with the helper only restructured | support-affected · R00 PASS · R01 PASS · R10 FAIL@A · R11 FAIL@A → U2 (suspicious), not S3 | `s3-masked-regression/control` |
| S3 | The same regression, and the test's file now imports a fake in place of the production code | support-affected · R00 PASS · R01 PASS · R10 FAIL@A · R11 PASS → S3 (most-suspicious) | `s3-swapped-import/planted` |
| S3, quiet | The same regression, and the test's file only gains another import | unchanged · R00 PASS · R11 FAIL@A → U2 (suspicious), not S3 | `s3-swapped-import/control` |
| S4 | Behaviour changes, and a shared helper that accepted both results now accepts only the new one | support-affected · R00 PASS · R01 FAIL@A · R10 PASS · R11 PASS → S4 (note) | `s4-support-discriminates/planted` |
| S4, quiet | The same behaviour change, with the helper only restructured | support-affected · R00 PASS · R01 PASS · R10 PASS · R11 PASS → U1 (neutral), not S4 | `s4-support-discriminates/control` |
| S5 | Behaviour changes, and a shared helper expects the new result in place of the old one | support-affected · R00 PASS · R01 FAIL@A · R10 FAIL@A · R11 PASS → S5 (verify) | `s5-expected-value-outside/planted` |
| S5, quiet | The same behaviour change, and the helper accepts the old result and the new | support-affected · R00 PASS · R01 PASS · R10 FAIL@A · R11 PASS → S3 (most-suspicious), not S5 | `s5-expected-value-outside/control` |
| S6 | An API and the shared helper that calls it change together, and the new code is wrong | support-affected · R00 PASS · R01 DNC(unit) · R10 DNC(unit) · R11 FAIL@A → S6 (suspicious) | `s6-red-at-head/planted` |
| S6, quiet | The same change without the mistake | support-affected · R00 PASS · R01 DNC(unit) · R10 DNC(unit) · R11 PASS → gate (indeterminate), not S6 | `s6-red-at-head/control` |

### Whole run

| Scenario | Given | Expected | Swift |
|---|---|---|---|
| B1 | More than 20% of the base's tests fail on the base, and the head fixes them | unchanged · R00 FAIL@A · R11 PASS → B1 (indeterminate) | `b1-broken-base/mostly-red` |
| B1, quiet | A base whose tests all pass | unchanged · R00 PASS · R11 PASS → U1 (neutral), not B1 | `b1-broken-base/control` |
| C1a | A changed hunk has lines no test executes | hunk: C1a (note) | not yet: coverage is M3 (SW-22, SW-23) |
| C1a, quiet | Tests execute every changed line of the hunk | hunk: not C1a | not yet: coverage is M3 |
| C1b | Tests execute the changed lines, and no linked row changes outcome | hunk: C1b (note) | not yet: coverage is M3 (SW-22, SW-23) |
| C1b, quiet | A test linked to the hunk changes outcome | hunk: not C1b | not yet: coverage is M3 |
| C2 | Only test support changes, and an existing test goes from red to green | run: C2 | `s1-green-by-fixture/planted` |
| C2, quiet | Only test support changes, and no outcome moves | run: not C2 | `s1-green-by-fixture/control` |
| C3 | The PR adds a test and changes no production code | run: C3 | `c3-test-only/planted` |
| C3, quiet | The PR adds the same test and changes production code | run: not C3 | `c3-test-only/control` |
| C4 | A data file in one module changes, and three tests fail that read it from a test target not depending on that module | run: C4 | `c4-wide-blast-radius/planted` |
| C4, quiet | The same edit, but only two tests read the file | run: not C4 | `c4-wide-blast-radius/control` |
| C5 | A flaky test executes no changed line | on a FLAKY row: C5 (note) | not yet: per-test coverage is M3 |
| C5, quiet | A flaky test executes a changed line | on a FLAKY row: not C5 | not yet: per-test coverage is M3 |
| CR1 | Two tests crash the process only when they run together, on both sides | run: CR1 | `cr1-unreproduced-crash/planted` |
| CR1, quiet | The same two tests, which never crash | run: not CR1 | `cr1-unreproduced-crash/control` |
| H1 | Production code regresses, and the head's test target gains a dependency, so old and new halves cannot be combined | support-affected · R00 PASS · R01 HARNESS-INCOMPATIBLE · R10 HARNESS-INCOMPATIBLE · R11 FAIL@A → H1 (indeterminate) | `sw9-new-test-dependency/planted` |
| H1, quiet | The same regression, and the base already had the dependency | unchanged · R00 PASS · R11 FAIL@A → U2 (suspicious), not H1 | `sw9-new-test-dependency/control` |
| Z1 | None: every combination of cells is matched by another rule or stopped (FI-5) | never fires | not possible: `RuleExhaustivenessTests` checks it |

## Change classes

| Class | Given | Swift |
|---|---|---|
| unchanged | The test and the test support it uses are the same; production code may differ | `u-regression/planted` |
| support-affected | The test is the same, and a helper it uses changed | `s1-green-by-fixture/planted` |
| modified-structural | The test's code changed, and its assertions and inputs are equivalent | `m1-m2-structural-or-looser/planted` |
| modified-assertive | An assertion was added, removed, loosened or tightened | `m2s-tightened/planted` |
| modified-input | A literal passed to the code under test changed | `m2-input-changed/planted` |
| expectation-rerecorded | A stored expected result that the test compares with changed | not yet: CL-4 is M3 |
| new | The test exists only at the head | `n2-new-api/planted` |
| dropped | The test exists only at the base | `x2-redundant-removal/with-code-change` |
| silenced | The test still exists and was disabled | `x5-silenced-not-executable/planted` |

## Outcomes

| Outcome | Given | Swift |
|---|---|---|
| PASS | The test ran and passed | `u-regression/control` |
| XPASS | A declared known issue did not happen | `u-known-issue-gone/planted` |
| FAIL@A | An assertion in the test's body failed | `u-regression/planted` |
| FAIL(setup) | The test's setup failed | `n1i-setup-failure/planted` |
| FAIL(outside) | The test failed at a place outside its body and setup | no fixture: `DarwinConsoleTests` |
| ERROR | The test ended with an uncaught error | `u-failure-shape/planted` |
| CRASH | The test ends its process, and does so again when it runs alone | `pbt-trap-found/planted` |
| TIMEOUT | The test never ends, also when it runs alone | no fixture: `WatchdogActivityEndToEndTests` |
| SKIPPED | The test skipped itself or is disabled | `u-newly-skipped/planted` |
| XFAIL | A declared known issue happened | `u-known-issue-gone/control` |
| DNC(unit) | The test's own code does not compile in this arm | `n2-new-api/planted` |
| DNC(collateral) | Code in the test's load unit that is in no test does not compile | `n1-beside-new-api/control` |
| DNC(target) | The whole build fails | `b1-broken-base/does-not-build` |
| HARNESS-INCOMPATIBLE | The two revisions' halves cannot be combined | `sw9-new-test-dependency/planted` |
| NOT-RUN | The test was filtered out, or this arm's build has no such test | no fixture: `TwinDeclarationTests` |
| UNATTRIBUTED | The process died, and no test does so alone | `cr1-unreproduced-crash/planted` |
| CANCELLED | The framework cancelled the test | no fixture: `SwiftTestingOutcomeMappingTests` |
| INFRA | The runner reported something the profile does not know, or cannot read (E124) | no fixture: `SwiftTestingOutcomeMappingTests`, `OwnTestingLibraryTests` |
| FLAKY | Repetitions disagree, by script | `pbt-q-below-one/planted` |
| UNCONFIRMED | An outcome changed once and was not confirmed | not yet: EX-7 is M3 |
| — | The test does not exist in this arm | no fixture: `LedgerGoldenTests` |
| · | The arm says nothing about this test | no fixture: `LedgerGoldenTests` |

## Capability flags

Each row says what must happen when the flag has the value shown: rules `disabled`, or a rule that `fires` or stays
`quiet`. A disabled rule is listed in the header with its reason;
it never guesses (NO-4).

| Flag | Value | Expected | Swift |
|---|---|---|---|
| `reports_skipped` | false | disabled: U6, U9, N5, X5. A skipped test reads PASS, marked passed-or-skipped (FI-10) | `xctest-lossy-channel/xctest` |
| `reports_skipped` | true | fires: U6. A test that newly skips itself | `xctest-lossy-channel/swift-testing` |
| `reports_expected_failure` | false | disabled: U10, N6, N7. A test whose known issue happens reads PASS | `xctest-lossy-channel/xctest` |
| `reports_xpass` | false | disabled: U7 | `xctest-lossy-channel/xctest` |
| `case_identity` | false | A parameterised test is one row, however many cases it has | no fixture: `CaseDeltaReportTests` |
| `exclude_granularity` | test | fires: N1. A test that does not compile is left out alone, and the others of its file have their results | `n1-beside-new-api/planted` |
| `assertion_site` | false | A new test that fails on old code and passes at head is N1i, never N1. With a known issue at head it is N7, never N6 | no fixture: `DisabledRulesTests` |
| `stack_frames` | false | Where-to-look links are static, and labelled so | no fixture: `LedgerGoldenTests` |
| `per_test_coverage` | false | disabled: C5, C1a, C1b. C1a and C1b need only aggregate coverage, so they stay on if any coverage ran. C4's coverage arm, WL-2 and WL-3 are off too | `n1-new-test-file/planted` |
| `in_process_parallelism` | true | fires: CR1. A crash takes other tests' results with it, so each is rerun alone. Here none crashes alone, and they read UNATTRIBUTED | `cr1-unreproduced-crash/planted` |
| `isolated_run` | false | A crash leaves the whole process UNATTRIBUTED | not yet: both Swift channels can run one test alone |
| `randomised_inputs` | true | quiet: S4. S5 is quiet too, and S3 fires in its place; no fixture shows it | `pbt-s4-randomised/planted` |
| `randomised_inputs` | false | fires: S4, on the same change | `pbt-s4-randomised/control` |

Swift Testing has every flag its runner can report. XCTest under SwiftPM is the lossy channel (§12.10).

## Appendix A: `ledger-pr42`

Its M1 variant is committed as JSON, terminal text and Markdown (`docs/conformance/ledger-pr42-m1.*`), and
`PRReportDocumentTests`, `LedgerGoldenTests` and
`MarkdownCommentTests` compare them byte for byte. Two limits:

- **It is made from a matrix written in the test (`LedgerFixture`), not from a repository.** It checks the rules and the
  reports, not a profile. No profile can be scored against it until the Ledger repository exists.
- **The v1.0 document is not written.** A.1's coverage, metrics and lint lines and A.4's commit review have no
  implementation, and A.5 is only a fragment.

## Gaps in the Swift fixtures

These scenarios have no fixture repository, though they are enabled:

- **Outcomes:** FAIL(outside), TIMEOUT, NOT-RUN, CANCELLED, INFRA, and the two structural marks (`—`, `·`),
  which the fixtures' keys do not state.
- **Flags:** `case_identity`, `assertion_site` and `stack_frames`.

Two findings from writing this:

- **No code reads five of the flags:** `case_identity`, `exclude_granularity`, `stack_frames`, `in_process_parallelism` and
  `isolated_run`. The Swift profile sets them, but changing them changes nothing. Swift's behaviour is right because it is
  built in; a second profile could not rely on them. `per_test_coverage` is in §11.2 but not in `CapabilityFlags`.
- **`pbt-q-below-one` has a known gap:** its cell reads `FLAKY(5/10)` where NO-6 (M3) will add `; sampled`.
