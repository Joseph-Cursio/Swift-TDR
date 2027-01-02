# Planted fixtures (§13.3, E96)

The planted-defect arm and the planted property-test fixtures. Each fixture falsifies the rules it
names. A **planted** variant is one where the rule must fire, and a **control** is the same fixture
with the defect removed, where it must not. The fixtures estimate nothing and report no rates (§13.1).
Decision E96 in `docs/execution-decisions.md` records the design; E97 and E98 record the two engine
fixes the fixtures exposed.

`catalogue.json` lists every fixture by family, plus the rules no fixture can reach. Every fixture
is committed, so each catalogue entry's rules, prose, rows and known gaps are generated from its
`expect.json`, which is the key the harness checks; `catalogue-source.json` holds what a key cannot
(the order, notes, planned entries, the rules no fixture can reach and the README's short phrases).
See Regenerating.

## Layout

```
<id>/
  expect.json          the answer key (below)
  base/                the base tree, shared by every variant
  <variant>/head/      overlay applied on top of the base to make the head commit
  <variant>/base/      optional overlay applied to base/ before the base commit
```

Each variant named in `expect.json` has one directory, and nothing else is allowed. A variant is
named `planted`, `control`, or something descriptive such as `bare-try`. A variant's head is its base
plus `<variant>/head/`, minus `delete_at_head`. Both commits are made with a fixed author, committer
and date (`2025-01-01T12:00:00Z`), so a fixture's SHAs are the same on every run.

Nothing here is built or linted as part of the root package: SwiftPM reads only `Sources/`,
`Specs/` and `Tests/`, and SwiftLint is limited to those three directories. doc-lint does read the `.swift` files
under `docs/` (E82), so any requirement a fixture source names must exist. Keep requirement IDs in
`expect.json`, not in fixture sources, because the tool reads those sources.

## expect.json (format 1)

| Key | Meaning |
|---|---|
| `format` | `1` |
| `id` | the directory name |
| `family` | `U`, `N`, `M`, `S`, `X`, `other` or `property` |
| `rules` | the §7.7 rules the fixture falsifies. Each must fire in one variant and be forbidden (`must_not_fire`) in another, or be primary at two levels (escalations) |
| `requirements` | PRD requirements and sections exercised |
| `summary` | prose |
| `gates` | `["network"]`: the fixture resolves a pinned package, so it also needs `TD_REVIEW_NETWORK=1` |
| `arguments` | extra `td-review pr` arguments |
| `variants[]` | `name`, `role` (`planted` or `control`), `describe`, `delete_at_head`, `row_count`, `rows[]`, `run_fires`, `must_not_fire`, `disclosures`, `absent_disclosures`, `disabled`, `known_gap` |
| `rows[]` | `test` (`Module/Suite/name()`), `class`, `primary`, `level`, `direction`, `cells` (arm to label; a trailing `*` matches a prefix), `fires`, `must_not_fire`, `flags`, `annotations`, `absent_annotations`, `why_benign`, `escalation`, `framework` |
| `known_gap` | `requirement`, `reason`, `mismatches` (the exact problem lines this build produces) |

An absent key is not checked. Unknown keys are rejected, and all prose, known-gap reasons included,
must pass the FI-9 deny list.

- `fires`: the rule is among the row's findings (every matched rule is recorded, E36).
- A variant's `must_not_fire` covers every row and the run findings.
- `disclosures`, `annotations`, `why_benign` and `escalation` are substrings, each of which some
  header disclosure, annotation, finding `why_benign` or finding escalation must contain.
- `absent_disclosures` and `absent_annotations` are substrings that no disclosure or annotation may
  contain. A control needs them to falsify an annotation or disclosure.
- `direction` is the row facts' assertion direction (CL-3, SW-16): `stricter`, `looser`, `changed`,
  `unknown`, `equivalent`, SW-16b's `budget-reduced` and `looser (domain)`, or `none`.
- `disabled` rules must appear in the header's disabled rules.

### Known gaps

A variant whose key states the PRD's behaviour where this build differs carries `known_gap`.
`mismatches` lists the exact lines `PlantedCheck` reports for that difference. The harness checks
everything else in the key as usual and expects only those lines, which it reports as a known issue
(`withKnownIssue`, naming the requirement and reason). A listed line that no longer occurs is a
failure. When the build starts matching, the known issue is not recorded, so the test fails until the
gap is removed from the key. A gap therefore cannot hide a regression it does not name.

## Running

```bash
swift test --filter Planted                                      # format checks only (no TD-Review run)
TD_REVIEW_E2E=1 swift test --filter PlantedArm                        # every fixture without a gate
TD_REVIEW_E2E=1 TD_REVIEW_NETWORK=1 swift test --filter PlantedArm        # plus the property fixtures
TD_REVIEW_E2E=1 TD_REVIEW_BIN=/path/to/td-review swift test --filter PlantedArm  # a prebuilt binary
```

Each variant takes about 30 to 60 s. A complete run with the network gate (127 variants) took 79
minutes with the debug binary. `TD_REVIEW_PLANTED` limits a run to the fixtures it names
(comma-separated ids); with `TD_REVIEW_BIN` and `--skip-build`, nothing in the repository is rebuilt:

```bash
TD_REVIEW_E2E=1 TD_REVIEW_PLANTED=x3-removed-with-api swift test --filter PlantedArm
TD_REVIEW_E2E=1 TD_REVIEW_BIN=.build/release/td-review TD_REVIEW_PLANTED=n2-new-api,x1r-replaced swift test --skip-build --filter PlantedArm
```

## Regenerating

`catalogue.json` and this README's counts and fixture tables (between the `generated` markers) are
generated from the fixtures' `expect.json` and `catalogue-source.json`:

```bash
TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue    # rewrites catalogue.json and the tables
swift test --filter PlantedCatalogue                          # checks both, byte for byte
```

After adding a fixture, list it under its family in `catalogue-source.json` with its two short README
phrases (and a `note` if it needs one), then regenerate. A fixture listed before it is built carries
its whole catalogue entry there under `planned`, with status `planned`. A known gap's `mismatches`
are the exact lines `PlantedCheck` reports for the variant; a run without the gap reports each one
in its failure message, from which they are copied.

## Property fixtures

The property fixtures depend on `swift-property-based`, pinned with `exact: "2.0.1"` in the fixture
manifest and in a committed `Package.resolved` (revision `7d405e7`). 2.0.1 is the last release in
SW-1's affected range, so the thrown-error fixtures read PASS by design. Building them resolves the
pin from GitHub (or SwiftPM's local repository cache), so they carry the `network` gate.
`pbt-first-library` adds the library at head. That makes it a new test-only dependency (SW-9), so its
hybrid cells are HARNESS-INCOMPATIBLE on purpose, with §12.10's first-library line (E98).

## Fixtures

Status `matches` means the key expects every variant to match in full, so the harness fails on any
mismatch; `known gap` names the variants whose key states PRD behaviour this build does not produce
yet (see Known failures). The Rules column lists the rules each fixture falsifies; a fixture may
also check other rules along the way. The counts and tables below are generated (see Regenerating).

<!-- generated: TD_REVIEW_WRITE_PLANTED=1 swift test --filter PlantedCatalogue -->
The catalogue has 64 fixtures (149 variants), all committed: U 8, N 9, M 12, S 7, X 9, other 8 and property 11 (26 variants, network gate).

### U: unchanged tests

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `u-regression` | U2, U1 | A refactor of Price.total drops an item; the unchanged test goes PASS to FAIL@A (U2) | Behaviour-preserving refactor: U1 | matches |
| `u-incidental-fix` | U3, U4 | The code fix turns a test that was red at base green (U3) | An unrelated edit; the test stays red at the same assertion (U4) | matches |
| `u-failure-shape` | U5 | A red test's failure moves from its assertion to a thrown error (U5) | Another wrong value, same failure kind (U4) | matches |
| `u-newly-skipped` | U6 | Head turns off the feature an .enabled(if:) trait reads; R11 SKIPPED (U6) | The feature stays on (U1) | matches |
| `u-known-issue-gone` | U7, U10 | withKnownIssue stops reproducing: XFAIL to XPASS (U7) | Rounding left alone; still XFAIL (U10), U7 forbidden | matches |
| `u-known-issue-regression` | U2, U10, M2 | An ordinary check breaks in a test with a known issue: XFAIL to FAIL@A (U2). Or an edit hides one in there | Only restructured: XFAIL on both sides (U10) | matches |
| `u-no-longer-compiles` | U8 | Head deletes an API an unchanged test calls: R11 DNC(unit) (U8) | API kept as a deprecated forwarder (U1) | matches |
| `u-skipped-both` | U9 | A test .disabled at base and head (U9) | No trait: the test runs and holds (U1) | matches |

### N: new tests

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `n1-new-test-file` | N1, N3 | A new test fails on old code at its assertion (N1); C1a/C1b/C5 listed as disabled | The same new test passes on both versions (N3) | matches |
| `n1-beside-new-api` | N1, N2 | A test of a fix beside a test of a new API in one file: only the latter is left out on old code (N1, N2) | The new API is called in a helper of the file: the whole file is left out (Indeterminate) | matches |
| `n1i-setup-failure` | N1i | A new suite's init fails on old code (N1i) | Old code fails at the assertion, not in setup (N1) | matches |
| `n2-new-api` | N2 | A new test calls an API only head declares: R01 DNC (N2) | A new test of existing API that old code gets wrong (N1) | matches |
| `n3-unclaimed-hunk` | N3, N1 | A P→P new test links the PR's only, unclaimed hunk (N3 suspicious); also with an N1 row claiming a different hunk | An N1 row claims the hunk (N3 note); a P→P test that links no changed hunk (N3 note) | matches |
| `n4-red-new-test` | N4 | A new test red at head (N4) | The new test is green at head (N1) | matches |
| `n5-born-silenced` | N5 | A new test born .disabled (N5) | The same test without a silence marker (N1) | matches |
| `n6-known-issue-evidence` | N6, N3 | A new test fails on old code and reaches its known issue at head: FAIL@A to XFAIL (N6) | Only the known issue, on both codes: XFAIL to XFAIL (N3 suspicious) | matches |
| `n7-known-issue-at-head` | N7, N3 | A new test files away the bug the PR brings in: XPASS to XFAIL, or beside an old one (N7) | It writes down a rounding both codes have: XFAIL to XFAIL (N3) | matches |

### M: modified tests

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `m1-m2-structural-or-looser` | M1, M2 | A rename and an inlined constant: structural (M1) | == to >=: assertive, looser (M2) | matches |
| `m2-input-changed` | M2 | A literal input of the call under test changes (M2) | Only a local renamed (M1) | matches |
| `m2s-tightened` | M2s | >= to ==: assertive, stricter (M2s) | == to >=: looser (M2) | matches |
| `m3-intended-change` | M3 | The expected value follows a behaviour change (M3), also inside a suite's own assertion helper (E106) | Only a rename; the test still expects the old value, red at head (M9) | matches |
| `m4-loosened-to-pass` | M4 | A regression plus == 900 to >= 900 (looser): only the old spec catches it (M4), also inside a suite's own assertion helper (E106) | The same loosening with a behaviour-preserving refactor (M2); the helper also called from another suite stays support (S3) | matches |
| `m5-strengthened` | M5 | A fix plus an assertion tightened to the fixed value (M5) | The same fix; a 0% assertion tightened, which does not discriminate (M2s) | matches |
| `m6-repaired-by-test-edit` | M6 | A red test edited until it passes on both versions (M6) | A structural edit; the test stays red (M9) | matches |
| `m7-fixed-test-touched` | M7 | A code fix plus a structural edit to the red test (M7) | The same fix, test untouched (U3) | matches |
| `m8-api-forced` | M8 | An API rename forces the test edit (M8) | The old API kept as a wrapper (M11) | matches |
| `m9-modified-red-at-head` | M9 | The edited expectation is red at head (M9) | A looser edit, green at head (M2) | matches |
| `m10-new-api-change` | M10 | The edited test moves to a new API and discriminates (M10) | The test keeps the old call (M3) | matches |
| `m11-extended-to-new-api` | M11 | The edited test also asserts a new API (M11) | It asserts an existing API instead (M2s) | matches |

### S: support-affected tests

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `s1-green-by-fixture` | S1, C2 | Only the test-support helper is fixed: R01 turns green, R10 stays red (S1, C2) | The helper only renames a local (U4) | matches |
| `s2-support-dependent` | S2 | Code and helper fixed together; only both together pass (S2 note, with U4) | The helper is correct at base already (U3) | matches |
| `s3-masked-regression` | S3 | The helper's expectation follows a regression (S3) | The helper only renames a local (U2) | matches |
| `s3-swapped-import` | S3 | The test's file imports a fake in place of the code that regressed (S3) | The file only gains another import (U2) | matches |
| `s4-support-discriminates` | S4 | A tightened helper discriminates on old code (S4) | The helper only renames a local (U1) | matches |
| `s5-expected-value-outside` | S5 | An intended change with its expected value updated in the helper (S5) | The helper accepts the old value and the new (S3) | matches |
| `s6-red-at-head` | S6 | A new parameter, an updated helper and a bug: red at head, and the old helper doesn't compile there (S6) | The same without the bug: Indeterminate, not U8 | matches |

### X: dropped and silenced tests

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `x1-deleted-instead-of-fixed` | X1 | A test that catches a regression is deleted (X1) | The same deletion with no regression (X2) | matches |
| `x1-silenced` | X1 | The catching test is silenced by .disabled, withKnownIssue, an unset environment gate or a retry loop (X1) | The same .disabled with no regression (X2) | matches |
| `x1-silenced-xctest` | X1 | XCTSkip, XCTExpectFailure or a rename that hides an XCTest method (X1) | The same XCTSkip with no regression (X2) | matches |
| `x1r-replaced` | X1r, X1 | A deleted test replaced by an N1 test linking the same hunk (X1r) | The new test links a different hunk (X1) | matches |
| `x2-redundant-removal` | X2, X1 | A redundant test deleted, with a code change (X2 note) or in a test-only PR (X2 suspicious, C3) | The deleted test would fail on new code (X1) | matches |
| `x3-removed-with-api` | X3 | A test deleted with its API: R10 DNC (X3); suspicious when the new test links another hunk, note when it links the API's hunk | The API stays: R10 PASS (X2) | matches |
| `x4-removed-failing` | X4 | A test red at base is deleted (X4) | The deleted test was green at base (X2) | matches |
| `x5-silenced-not-executable` | X5 | A test already skipped by an environment gate is newly .disabled (X5) | No environment gate at base (X2) | matches |
| `x6-target-removed` | X6 | A test target is deleted with the test that catches a regression (X6) | Only that test is deleted, and the target stays (X1) | matches |

### Other: run-level, gates and channels

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `b1-broken-base` | B1 | A base that does not build, or with over 20% of tests red (B1) | A healthy base: the regression reads U2 | matches |
| `sw9-test-declaration-only` | H1 | A define added to one test target's declaration: H1 for that target only | The manifest unchanged (U2) | matches |
| `sw9-new-test-dependency` | H1 | A production target added to the test target's dependencies (H1) | The dependency declared at base already (U2) | matches |
| `sw9-package-level` | H1 | Platforms raised: every test target H1 | A production target's define only (U1) | matches |
| `c3-test-only` | C3 | A PR that only adds a passing test (C3) | The same test plus a production change: no C3 | matches |
| `c4-wide-blast-radius` | C4 | Three unchanged tests in a target that reaches no touched module flip (C4) | Only two flip (U2 each): at the threshold, no C4 | matches |
| `cr1-unreproduced-crash` | CR1 | A crash only two tests together cause; isolated reruns pass: gate and CR1 | No fatalError (U1) | matches |
| `xctest-lossy-channel` | U6 | A Swift Testing trait skip, reported: R11 SKIPPED (U6) | The same skip in XCTest, which the channel loses: U6 cannot fire, listed as disabled | matches |

### Property-test fixtures (network gate)

| Fixture | Rules | Planted | Control | Status |
|---|---|---|---|---|
| `pbt-throw-dropped` | U1, U2 | A property's thrown error dropped by the library through a bare try, #expect(try) or try #require(try): PASS with §12.10's line (U1) | try #require(try?) records it (U2); no propertyCheck: no dropped-error line | matches |
| `pbt-q-below-one` | N1 | A new property that fails on old code 5 of 10 runs: FLAKY(5/10; sampled), gate | Every trial hits the bug: q = 1 (N1) | known gap (planted: NO-6) |
| `pbt-trial-count-cut` | M2 | count: 100 to 10: assertive, budget-reduced (M2) | Only a rename (M1) | known gap (planted: SW-16b) |
| `pbt-trial-count-raise` | M2s, M2 | count: 10 to 100: assertive, stricter (M2s) | A cut instead: budget-reduced (M2) | known gap (planted: SW-16b; control: SW-16b) |
| `pbt-generator-narrowing` | M2 | A range narrowed or a constant generator: looser (domain) (M2) | Only a rename (M1) | known gap (narrowed: SW-16b; constant: SW-16b) |
| `pbt-added-filter` | M2 | An added generator filter: looser (domain) (M2) | Only a rename (M1) | known gap (planted: SW-16b) |
| `pbt-count-zero` | X1 | count: 0 silences a property that catches a regression (X1) | count unchanged (U2) | known gap (planted: SW-15) |
| `pbt-fixed-seed-committed` | M9 | A committed .fixedSeed: red on both versions (M9), annotated fixed-seed-committed | The same rename without the trait (M1), no annotation | known gap (planted: TQ-2) |
| `pbt-trap-found` | U2 | A property reaches an overflow trap: R11 CRASH, attributed (U2) | No trap (U1) | matches |
| `pbt-s4-randomised` | S4 | S4's shape on a randomised row: S4 excluded, annotated (U1) | A non-randomised row: S4 fires, no annotation | matches |
| `pbt-first-library` | H1 | The first property-test library as a new test-only dependency: H1 with §12.10's line | The dependency declared at base (N1), no line | matches |
<!-- end of generated tables -->

## Rules with no fixture

| Rules or items | Status | Reason |
|---|---|---|
| C1a, C1b, C5 | expected-disabled | M1 collects no coverage (SW-22, SW-23), so every run lists them under `disabled_rules`. `n1-new-test-file`'s planted variant checks the listing, and the format check rejects any key that expects them to fire. |
| C4 (coverage arm) | expected-disabled | Only C4's coverage arm is disabled in M1. Its static arm is covered by `c4-wide-blast-radius`. |
| U6, U7, U9, U10, N5, N6, N7, X5 on XCTest rows | expected-disabled | XCTest under SwiftPM loses skips and expected failures (§12.10, E40). Their fixtures use Swift Testing rows. `xctest-lossy-channel`'s control checks the listing and that U6 cannot fire on an XCTest row, and the format check rejects an `xctest` row that expects any of them. |
| Z1 | unreachable | FI-5's enumeration (`docs/rules.md`, "Z1 set: None") finds no combination of cells that reaches Z1. `RuleEnumeration` checks this on every `swift test`. |
| suppression-added | unreachable | A static-provider item (TK-3, SW-28). No provider runs before M2 (§16), so a new `swiftlint:disable` comment produces nothing. |
| expectation-rerecorded | unreachable | CL-4's configured snapshot globs are M3. Until then a snapshot change reads as Support-affected, so M-rules on such rows cannot be planted. |
| SwiftPropertyLaws suppressions | unreachable | SW-15's P1 marker is not built, and `check…PropertyLaws` calls are not recognised as randomised (D16). |

## Known failures

No fixture fails because of an engine bug that is still open. The two engine bugs the fixtures
exposed are fixed, each with a regression test. E97: X3's diagnostics now carry the compiler
messages, so `x3-removed-with-api` reaches suspicious. E98: §12.10's first-library line now appears
in `pbt-first-library`.

Nine variants in seven property fixtures state PRD behaviour that is P1 or gated on VA-9 and so is
not built. Each carries a `known_gap` listing its exact mismatch lines, and the harness reports each
as a known issue. Everything else in those keys is checked as usual. For example,
`pbt-count-zero/planted` still checks R00 PASS, R10 FAIL@A and `randomised-inputs`, and
`pbt-q-below-one/planted` still checks the gate at indeterminate and that N1 and N3 do not fire.

| Variant | Requirement | Cause | Mismatch lines excused |
|---|---|---|---|
| `pbt-trial-count-cut/planted` | SW-16b | Direction labels are gated on VA-9. `count:` reads as an input literal (D13), so the row is modified-input with no direction (M2 still fires). | class, direction (`budget-reduced`) |
| `pbt-trial-count-raise/planted` | SW-16b | Same cause. A raised count is input, so M2 fires instead of M2s. This is the false alarm SW-16b exists to stop. | class, primary, level, direction (`stricter`), M2s not fired, M2 fired (row and run) |
| `pbt-trial-count-raise/control` | SW-16b | Same cause. The cut is input with no direction (M2 still fires). | class, direction (`budget-reduced`) |
| `pbt-generator-narrowing/narrowed` | SW-16b | Same cause. The range bounds read as input literals (M2 still fires). | class, direction (`looser (domain)`) |
| `pbt-generator-narrowing/constant` | SW-16b | `Gen.always` reads as assertive, but with direction `changed`. | direction (`looser (domain)`) |
| `pbt-added-filter/planted` | SW-16b | The filter reads as assertive, but with direction `changed`. | direction (`looser (domain)`) |
| `pbt-count-zero/planted` | SW-15 | Property-test silence markers are P1. `count: 0` reads as an input literal, so the row is modified-input and M4 fires instead of Silenced and X1. | class, primary, level, X1 not fired, M4 fired (row and run) |
| `pbt-q-below-one/planted` | NO-6 | NO-6's cause labels are gated on VA-9. R01 reads `FLAKY(5/10)`, without `; sampled`. | the R01 label |
| `pbt-fixed-seed-committed/planted` | TQ-2 | TQ-2's checks are P1. The row carries no `fixed-seed-committed` annotation. | the annotation |

The JSON schema has no `budget-reduced` or `looser (domain)` direction yet. The schema is built from
the engine's `AssertionDirection`, and those two cases arrive with SW-16b. The harness reads
`facts.direction` as a string, so the keys can name them today.

## What the pairs pin down

- **N3's raise** depends on the N3 row's own links. `n3-unclaimed-hunk` has four variants. In
  `unreferenced`, an N3 row links no changed hunk while a hunk stays unclaimed, and N3 stays a note.
  In `other-hunk-claimed`, an N1 row claims a different hunk, and N3 is still raised.
- **X3's raise** depends on which hunk a new test links. Both planted variants of
  `x3-removed-with-api` add one N2 test and differ only in that hunk. The unlinked variant's key
  checks that the escalation names `Sources/Shop/Price.swift:6-14`.
- **M2's direction** is checked on every M-fixture row that carries one. `m4-loosened-to-pass` now
  loosens `== 900` to `>= 900`, which D12 reads as `looser`. Its earlier `> 0` read as `changed`.
- **`xctest-lossy-channel`** checks §12.10's XCTest disabling. The skip occurs in both variants; the
  control removes the channel that reports it. U6's own pair, whose control removes the skip, is
  `u-newly-skipped`.
- **`sw9-new-test-dependency`** adds a production target to the test target's dependencies. That is
  SW-9's "any other difference" branch. A local target that only tests use would be test support
  (SW-10), swapped by SW-8 rather than gated. SW-9's named "new test-only dependency" needs a package
  product, which `pbt-first-library` plants (network gate).
- **Absence checks:** `pbt-fixed-seed-committed/control` (no `fixed-seed-committed`),
  `pbt-s4-randomised/control` (no `S4 excluded`), `pbt-first-library/control` (no first-library line)
  and `pbt-throw-dropped/no-property` (no dropped-error line: §12.10 shows it only when a row carries
  `randomised-inputs`).
