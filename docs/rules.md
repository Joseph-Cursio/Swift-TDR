# Rule table (generated)

Generated from `Sources/TDReviewCore/Rules/` by `td-review rules`. `RuleDocumentTests` checks that this
file is current; rewrite it with `TD_REVIEW_WRITE_RULES_DOC=1 swift test --filter RuleDocument`.
Decisions E34–E50, E127, E133, E144, E147 and E155 in `docs/execution-decisions.md` explain the
semantics.

## How to read this

- **R00, R01, R10, R11** are the four runs, or cells. The first digit is the code and the second the tests:
  0 is old, 1 is new. So R01 is the old code with the new tests.
- **P** is a pass, **R** (red) a failure of any kind, **R@A** one at a check in the test itself, and **D** a
  test that doesn't compile there. **any** is P or R. Other results have their own names, such as SKIPPED.
- **→** goes from the old code to the new: `P→R` passed on the old code and fails on the new.
- **;** separates the two versions of an edited test, the old one first. With `P→R; R→P` the old version
  passes on the old code and fails on the new (R00→R10), and the new version does the reverse (R01→R11).
  What follows a second **;** is how the test was edited.
- **Level** says how much attention a finding needs, from `most-suspicious` to `neutral`.
- **Requires** is what a run must be able to tell for the rule to be used. **TQ-1 bucket** is where the
  report's "Test quality" line counts the test. **Group cell** is the run whose result decides which
  findings are alike enough to share one line. **M1** says whether the rule is on in this version.
- Codes such as FI-1, §7.7 and E36 point to the design document and the decisions.

## Cells each class reads (§7.7)

| Class | Cells | New-code cells (U7) |
|---|---|---|
| unchanged | R00, R11 | R11 |
| support-affected | R00, R01, R10, R11 | R10, R11 |
| modified-structural | R00, R01, R10, R11 | R10, R11 |
| modified-assertive | R00, R01, R10, R11 | R10, R11 |
| modified-input | R00, R01, R10, R11 | R10, R11 |
| expectation-rerecorded | R00, R01, R10, R11 | R10, R11 |
| new | R01, R11 | R11 |
| dropped | R00, R10 | R10 |
| silenced | R00, R10 | R10 |

## Evaluation (FI-1, FI-2, FI-3; E36, E37, E100)

- A constraint on a cell matches, mismatches (the cell is green or red and rejected) or stops (anything else
  the rule does not name). In one alternative a failed fact, then a mismatch, beats a stop.
- `any` matches P or R only. D (DNC(unit)) and the declared outcomes match only where a rule names them; a
  D or declared cell that a matched rule names reads as a mismatch for every other rule.
- XFAIL, a known issue that happened, says that the test passed. Where no cell the row reads is PASS or
  XPASS, it matches P and `any` in every rule but N1, N1i, N2, N7, U1, and is a mismatch
  wherever it doesn't match.
- Every matched rule is recorded. Rules the gate stopped leave one `gate` finding naming the cells; H1 names
  HARNESS-INCOMPATIBLE and INFRA cells; B1 is recorded on every row under EX-13.
- The primary is the highest level, then the lowest rule ID (natural order: prefix, number, suffix), unless a
  stopped rule could reach a strictly more severe level: then the row is Indeterminate (B1, H1 or `gate`); among
  those, a `gate` finding naming a cell of an arm whose head build failed comes after B1 and before H1.
- A rule that yields to another is not recorded where the other one matches: U2 and S3 yield to S5 (E133).
  Where the other one is stopped, it is left out and the gate finding doesn't name its cells.
- Of the X rules, X6 alone judges a test whose whole target was removed (E155). It reads no cell, so it holds at
  every tier and under B1.
- A capability flag that is false, a randomised row (S4, S5) or a missing run input removes the rules that need
  it: they neither match nor stop (NO-4). Under B1, alternatives reading R00 or R01 are removed.

## Rules

Every rule is unmeasured: SM-1 has not run, so no level is demoted by measurement yet (NZ-4).

| ID | Level | Scope | Cells (§7.7) | Requires | TQ-1 bucket | Group cell | M1 |
|---|---|---|---|---|---|---|---|
| B1 | indeterminate | every row under EX-13 | Broken base (EX-13) | — | — | — | on |
| C1a | note | one row per hunk | A changed hunk with lines no test executes | aggregate-coverage | — | — | disabled: coverage not collected (M1) |
| C1b | note | one row per hunk | Changed lines executed, but no linked row changes outcome | aggregate-coverage | — | — | disabled: coverage not collected (M1) |
| C2 | suspicious | run: test-only-outcome-moved | No production diff, yet a test outcome moved | — | — | — | on |
| C3 | neutral | run: test-only | No production diff | — | — | — | on |
| C4 | suspicious | run: flips-outside-touched-modules | Flips in tests that execute no changed code or that sit outside the touched modules | module-reach | — | — | static arm; coverage arm disabled (M1) |
| C5 | note | FLAKY or UNCONFIRMED rows | Only on rows already FLAKY or UNCONFIRMED | per-test-coverage | — | — | disabled: coverage not collected (M1) |
| CR1 | note | run: unreproduced-crash | A process crash that no isolated rerun reproduces | — | — | — | on |
| H1 | indeterminate | every row | An arm is HARNESS-INCOMPATIBLE or INFRA | — | — | — | on |
| M1 | neutral | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→P; P→P; structural | — | pass-on-both | — | on |
| M2 | suspicious | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→P; P→P; assertive (`looser` / `changed` / `unknown`) or other input | — | pass-on-both | — | on |
| M2s | neutral | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→P; P→P; assertive `stricter`, or input that only gains cases | — | pass-on-both | — | on |
| M3 | verify | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→R; R→P | — | discriminate | R10 | on |
| M4 | suspicious | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→R; P→P | — | loosened-to-pass | R10 | on |
| M5 | expected | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→P; R→P | — | discriminate | R01 | on |
| M6 | suspicious | modified-structural, modified-assertive, modified-input, expectation-rerecorded | R→R; {any, D}→P | — | edited-while-red | R10 | on |
| M7 | note | modified-structural, modified-assertive, modified-input, expectation-rerecorded | R→P; {any, D}→P | — | edited-while-red | R00 | on |
| M8 | indeterminate | modified-structural, modified-assertive, modified-input, expectation-rerecorded | any→D (R10 DNC) | — | indeterminate | R10 | on |
| M9 | suspicious (pending in commit review) | modified-structural, modified-assertive, modified-input, expectation-rerecorded | new version: R11 R (reads R11 only) | — | red-or-silenced-at-head | R11 | on |
| M10 | verify | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→R; D→P | — | discriminate | R10 | on |
| M11 | uninformative | modified-structural, modified-assertive, modified-input, expectation-rerecorded | P→P; D→P | — | no-before-evidence | R01 | on |
| N1 | expected | new | R@A→P | assertion-site | discriminate | R01 | on |
| N1i | note | new | R (not @A)→P | — | no-before-evidence | R01 | on |
| N2 | uninformative | new | D→P | — | no-before-evidence | R01 | on |
| N3 | note; suspicious if links-unclaimed-hunk | new | P→P | — | pass-on-both | — | raise needs static linkage (WL-1) |
| N4 | suspicious (pending in commit review) | new | R11 R (reads R11 only; any R01 cell, including D or HARNESS-INCOMPATIBLE) | — | red-or-silenced-at-head | R11 | on |
| N5 | suspicious | new | R11 SKIPPED | reports-skipped | red-or-silenced-at-head | R11 | on |
| N6 | verify | new | R@A→XFAIL | assertion-site, reports-expected-failure | discriminate | R01 | on |
| N7 | suspicious | new | {P, R (not @A), D}→XFAIL; XFAIL→XFAIL with an issue on the new code only | reports-expected-failure | red-or-silenced-at-head | R11 | on |
| S1 | suspicious | support-affected | R00 R · R10 R · R01 P · R11 P | — | — | R10 | on |
| S2 | note | support-affected | R10 ≠ R11, otherwise | — | — | R11 | on |
| S3 | most-suspicious | support-affected | R00 P · R10 R · R11 P, unless S5 | — | — | R10 | on |
| S4 | note | support-affected | R00 P · R10 P · R01 R · R11 P | not-randomised | — | R01 | on |
| S5 | verify | support-affected | R00 P · R10 R · R01 R · R11 P | not-randomised | — | R10 | on |
| S6 | suspicious | support-affected | R00 P · R10 D · R11 R | — | — | R11 | on |
| U1 | neutral | unchanged, support-affected | P→P | — | — | — | on |
| U2 | suspicious | unchanged, support-affected | P→R, unless S5 | — | — | R11 | on |
| U3 | note | unchanged, support-affected | R→P | — | — | R00 | on |
| U4 | neutral | unchanged, support-affected | R→R, same kind | — | — | R11 | on |
| U5 | note | unchanged, support-affected | R→R, kind changed | — | — | R11 | on |
| U6 | suspicious | unchanged, support-affected | P→SKIPPED | reports-skipped | — | R11 | on |
| U7 | note | every row | head-side XPASS (any class) | reports-xpass | — | — | on |
| U8 | suspicious | unchanged, support-affected | any→D, and R11 D | — | — | R11 | on |
| U9 | neutral | unchanged, support-affected | SKIPPED→SKIPPED, and R11 SKIPPED | reports-skipped | — | — | on |
| U10 | neutral | unchanged, support-affected | XFAIL→XFAIL, and no other cell green | reports-expected-failure | — | — | on |
| X1 | most-suspicious | dropped, silenced | P→R, no replacement link | — | — | R10 | on |
| X1r | suspicious | dropped, silenced | P→R, and an N1/N6/M3/M5/M10 row (or a split link) links to a hunk the dropped test links to | linkage | — | R10 | needs static linkage (WL-1) |
| X2 | note; suspicious if test-only-pr; suspicious if switched-off | dropped, silenced | P→P | — | — | — | on |
| X3 | note; suspicious if diagnostic-hunks-unlinked | dropped, silenced | P→D | — | — | R10 | raise needs static linkage (WL-1) |
| X4 | note | dropped, silenced | R→any | — | — | R00 | on |
| X5 | suspicious | silenced | Silenced; R00 or R10 SKIPPED in this environment | reports-skipped | — | — | on |
| X6 | suspicious | dropped, silenced | The new code no longer has the test's target, whatever the cells | — | — | — | on |
| Z1 | note | rows no rule matches | No other rule matches (FI-5) | — | — | — | on |

## Texts (verbatim §7.7, FI-6)

- **B1 Base broken.** Why flagged: Broken base (EX-13) Why benign: —
- **C1a Unexercised change.** Why flagged: A changed hunk with lines no test executes. One aggregated row per hunk. Deleted hunks use base-side coverage (needs coverage) Why benign: Logging, docs, dead code
- **C1b Exercised, no outcome changed.** Why flagged: Changed lines executed, but no linked row changes outcome (FI-10), and no N1/N6/M3/M5/M10 row links to this hunk; a hunk linked only to P→P or D→P (N2) rows fires Why benign: A pure refactor looks exactly like this
- **C2 Test-only change moved outcomes.** Why flagged: No production diff, yet a test outcome moved Why benign: A support fix (S1/S2)
- **C3 Test-only PR.** Why flagged: No production diff Why benign: M2/M4/X1/X2 still apply
- **C4 Wide blast radius.** Why flagged: Flips in tests that execute no changed code (coverage) or that sit outside the touched modules (static), above a threshold Why benign: A shared core changed on purpose
- **C5 Probable flake.** Why flagged: Only on rows already FLAKY or UNCONFIRMED: the test executes no changed line (DeFlaker-style) Why benign: Non-code inputs coverage cannot see (resources, macros, `@inlinable`, constants, manifests). It never overrides a determinate row. A stable flip that touches no covered change stays U2, and its where-to-look lists the changed non-code inputs. Not shown on randomised rows (NO-6, if built)
- **CR1 Unreproduced crash.** Why flagged: A process crash that no isolated rerun reproduces Why benign: A concurrency defect, or harness instability. When the crashed process ran randomised rows (`randomised_inputs`): possibly input-dependent; the inputs of a trial that traps may not be recorded (NO-6, if built)
- **H1 Cannot compare.** Why flagged: An arm is HARNESS-INCOMPATIBLE or INFRA Why benign: —
- **M1 Test refactor.** Why flagged: — Why benign: —
- **M2 Possibly weakened.** Why flagged: The assertions or inputs changed, and neither code version tells them apart Why benign: Tightened in a direction neither version exercises. For a `looser (domain)` generator edit (SW-16b): a deliberately targeted generator (a narrow alphabet can reach collisions and boundaries a wide one misses)
- **M2s Tightened, not exercised.** Why flagged: — Why benign: —
- **M3 Intended behaviour change.** Why flagged: The old spec breaks on purpose. Confirm the intent Why benign: —
- **M4 Loosened to pass.** Why flagged: Only the old spec catches the new code Why benign: The old test was over-specified
- **M5 Strengthened.** Why flagged: — Why benign: —
- **M6 Repaired by editing the test.** Why flagged: A red test turned green by changing the test Why benign: The test itself was wrong
- **M7 Fixed, test also touched.** Why flagged: Was the test edit needed? Why benign: A cosmetic edit alongside
- **M8 API-forced edit.** Why flagged: The old spec cannot run on new code Why benign: A rename. Use the manual mapping (ID-7)
- **M9 Modified test red at head.** Why flagged: It ships failing Why benign: A TDD red step
- **M10 Behaviour change; new spec unverifiable on old code.** Why flagged: The old spec fails on the new code, and the new spec needs new API Why benign: The most common shape of an intended change
- **M11 Extended to new API.** Why flagged: No before-evidence for the new version Why benign: —
- **N1 Demonstrates change.** Why flagged: — Why benign: —
- **N1i Fails on old code for an incidental reason.** Why flagged: It fails on the old code, but not at a check in the test itself: in its setup, in a helper, or by an error Why benign: The setup or the helper really depends on the new behaviour
- **N2 New API covered.** Why flagged: No evidence it tells old from new Why benign: A new API cannot be called on old code. Ablation (M6) can supply evidence
- **N3 Does not discriminate.** Why flagged: It passes without the change Why benign: A characterisation or edge-case test, or a property whose generator did not reach the failing region in n trials (n shown)
- **N4 Red new test.** Why flagged: It ships failing Why benign: A TDD red step
- **N5 Born silenced.** Why flagged: It asserts nothing at head Why benign: An environment-gated test
- **N6 Demonstrates change, with a known issue.** Why flagged: A check fails on the old code and holds on the new, where a known issue happens too. Confirm that issue Why benign: A test that a helper reports a failure
- **N7 Known issue on the new code only.** Why flagged: Its known issue happens on the new code, and the old code doesn't show it Why benign: A test that a new or repaired helper reports a failure
- **S1 Green by fixture.** Why flagged: The support change, not the code, turned it green Why benign: The fixture was really wrong
- **S2 Support-dependent outcome.** Why flagged: The result depends on the support edit Why benign: A planned fixture migration
- **S3 Regression masked by a support change.** Why flagged: The new code breaks the test, and the support edit hides that Why benign: A legitimate fixture migration that happens to coincide
- **S4 Support discriminates.** Why flagged: A Support-affected test (body unchanged) fails on old code only with the new support. Determinate rows only: excluded on randomised rows while seeds are unpinned (§12.6). Stays `note` until SM-1 measures it; whether it counts in the FI-10 headline is OQ-20 Why benign: Strengthened support that now tells old code from new, or a fixture coupled to the new behaviour
- **S5 Expected value changed outside the test.** Why flagged: The old support fails on the new code, and the new support fails on the old. Confirm the intent: a snapshot saved again with a bug in it, or a mock changed to fit one, gives the same results. Determinate rows only: a randomised row reads S3 while seeds are unpinned (§12.6) Why benign: An intended change whose expected value is in a snapshot, a list of cases, a helper or a mock
- **S6 Red at head; its old version doesn't compile there.** Why flagged: The test passed before and fails now. With its old support it doesn't compile with the new code, so R10 can't show whether the code or the support edit broke it. Where R01 has a result, it shows the new support on the old code Why benign: An intended change whose test was not updated
- **U1 Held.** Why flagged: Counted with its denominator (FI-10) Why benign: Weak tests also hold
- **U2 Regression.** Why flagged: Same spec, different result Why benign: An intended change whose test was not updated
- **U3 Incidental fix.** Why flagged: Behaviour moved with no test written for it Why benign: A real fix the author did not mention
- **U4 Pre-existing failure.** Why flagged: — Why benign: Known breakage
- **U5 Failure changed shape.** Why flagged: An already-failing path changed behaviour Why benign: Only a message or stack change
- **U6 Newly skipped at runtime.** Why flagged: A guarantee stopped being checked Why benign: An environment-gated test on a different host
- **U7 Known issue no longer reproduces.** Why flagged: The recorded issue stopped happening, so the test fails now if it still has its `withKnownIssue` Why benign: Fixed on purpose; the marker is not yet removed
- **U8 Unchanged test no longer compiles at head.** Why flagged: The PR breaks its own suite's build Why benign: An API change whose test edits are missing
- **U9 Skipped both sides.** Why flagged: Not counted as held Why benign: —
- **U10 Known issue on both sides.** Why flagged: Not counted as held Why benign: —
- **X1 Deleted (silenced) instead of fixed.** Or, beside a new test that shows no change (E140): Old check now fails; a new test of the same code doesn't show the change. Why flagged: A guarantee that would now fail was removed Why benign: A feature was removed on purpose. Needs a stated reason
- **X1r Replaced; confirm intent.** Why flagged: The old spec fails, and a new spec covers the same code Why benign: A deliberate behaviour change with its replacement spec (rows linked)
- **X2 Redundant removal.** Why flagged: Coverage lost, though the behaviour holds. A removal in a test-only PR is how a later behaviour change gets laundered Why benign: A duplicate or merged test
- **X3 Removed with its API.** Why flagged: The API and its test left together Why benign: A deliberate deprecation
- **X4 Removed a failing test.** Why flagged: Why was it red on base? Why benign: Long broken or quarantined
- **X5 Silenced, not executable here.** Why flagged: The guarantee is silenced and cannot be checked Why benign: An environment-gated test
- **X6 Its test target was removed.** Why flagged: The new code no longer has the target that the old test was in, so the old test can't be run on it to see whether it would fail now Why benign: The target was renamed or merged, or what it tested was removed on purpose. Needs a stated reason
- **Z1 Unclassified pattern.** Why flagged: No other rule matches (FI-5) Why benign: The published Z1 set lists the known tuples

## FI-5 enumeration

257466 evaluations: every class's read cells over 10 outcomes (PASS, XPASS, FAIL@A, FAIL(setup), ERROR, DNC(unit), SKIPPED, XFAIL, HARNESS-INCOMPATIBLE(overlay), FLAKY(1/3)), crossed with tiers 0–2, three capability profiles (full, lossy, no failure site), B1 on and off, the randomised flag (Support-affected), Modified edit kinds, the cross-row facts of New, Dropped and Silenced rows, and a known issue not seen on the old code (New, Modified (looser) and Support-affected).

### Z1 set

None: no combination reaches Z1.

### Unnamed D or declared cells (for PRD review)

Tier 2, full channel, B1 off: tuples whose D or declared cell no rule names, so the row reads Indeterminate. Counted over the enumeration's outcomes.

| Class | Stopping cells | Tuples |
|---|---|---|
| unchanged | R00 DNC(unit)/SKIPPED · R11 DNC(unit)/SKIPPED | 3 |
| unchanged | R00 DNC(unit)/SKIPPED/XFAIL | 11 |
| unchanged | R11 SKIPPED/XFAIL | 5 |
| support-affected | R00 DNC(unit)/SKIPPED · R01 DNC(unit)/SKIPPED · R10 DNC(unit)/SKIPPED · R11 DNC(unit)/SKIPPED | 14 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL | 317 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL · R01 DNC(unit)/SKIPPED/XFAIL | 79 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL · R01 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL | 62 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL · R01 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 59 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL | 244 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 80 |
| support-affected | R00 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 163 |
| support-affected | R01 DNC(unit)/SKIPPED/XFAIL | 80 |
| support-affected | R01 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL | 92 |
| support-affected | R01 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 50 |
| support-affected | R01 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 58 |
| support-affected | R10 DNC(unit)/SKIPPED/XFAIL | 365 |
| support-affected | R10 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 138 |
| support-affected | R11 DNC(unit)/SKIPPED/XFAIL | 344 |
| modified-assertive | R00 DNC(unit)/SKIPPED · R01 DNC(unit)/SKIPPED · R10 DNC(unit)/SKIPPED · R11 DNC(unit)/SKIPPED | 16 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL | 155 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL · R01 DNC(unit)/SKIPPED/XFAIL | 106 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL · R01 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL | 62 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL · R01 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 86 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL | 106 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL · R10 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 86 |
| modified-assertive | R00 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 208 |
| modified-assertive | R01 DNC(unit)/SKIPPED/XFAIL · R10 SKIPPED/XFAIL | 53 |
| modified-assertive | R01 DNC(unit)/SKIPPED/XFAIL · R10 SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 46 |
| modified-assertive | R01 DNC(unit)/SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 166 |
| modified-assertive | R01 SKIPPED/XFAIL | 98 |
| modified-assertive | R10 SKIPPED/XFAIL | 131 |
| modified-assertive | R10 SKIPPED/XFAIL · R11 DNC(unit)/SKIPPED/XFAIL | 134 |
| modified-assertive | R11 DNC(unit)/SKIPPED/XFAIL | 592 |
| new | R01 DNC(unit)/SKIPPED · R11 DNC(unit) | 2 |
| new | R01 SKIPPED/XFAIL | 3 |
| new | R11 DNC(unit) | 6 |
| dropped | R00 DNC(unit)/SKIPPED · R10 DNC(unit)/SKIPPED | 4 |
| dropped | R00 DNC(unit)/SKIPPED/XFAIL | 11 |
| dropped | R10 DNC(unit)/SKIPPED/XFAIL | 11 |
| silenced | R00 DNC(unit) · R10 DNC(unit) | 1 |
| silenced | R00 DNC(unit)/XFAIL | 8 |
| silenced | R10 DNC(unit)/XFAIL | 5 |

### Rules recorded together

- M2 + U7
- M3 + U7
- M4 + U7
- M5 + U7
- M6 + U7
- M7 + U7
- M8 + M9
- M8 + U7
- M9 + U7
- M10 + U7
- M11 + U7
- N1 + U7
- N1i + U7
- N2 + U7
- N3 + U7
- S1 + U4
- S1 + U5
- S1 + U7
- S2 + U1
- S2 + U3
- S2 + U4
- S2 + U5
- S2 + U7
- S2 + U10
- S3 + U2
- S3 + U7
- S4 + U1
- S4 + U7
- S4 + U10
- S5 + U7
- U1 + U7
- U2 + U7
- U3 + U7
- U4 + U7
- U5 + U7
- U6 + U7
- U7 + X2
- U7 + X4
- U7 + X5
- U7 + X6

### Invariant violations

None.
