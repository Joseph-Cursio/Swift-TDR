### TD-Review: `3f1c2ab` → `7a44e10`

**3 of 215 tests change outcome between old and new code (2 suspicious · 1 expected).**\
SUSPICIOUS 3 · NOTE 1 · INDETERMINATE 1 · UNINFORMATIVE 1 · EXPECTED 1 · HELD 208; whether they execute the change: unknown\
1 test fails on the new code: `LedgerTests.FormatterTests/formatsZeroAmount()`\
1 test deleted or silenced: `LedgerTests.LegacyTests/testTruncatesNegative()` (deleted, X1r Replaced; confirm intent)\
Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · 1 no before-evidence (N2) · guarantees removed: 1 (X1r) · mutation: not run (test strength on changed lines unknown)\
Lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first

| Level | Test | Class | old code | new code | Finding | Where to look |
|---|---|---|---|---|---|---|
| SUSPICIOUS | `LedgerTests.LegacyTests/testTruncatesNegative()` | dropped | PASS | **FAIL@A** | **X1r Replaced; confirm intent** (replacement: `roundsNegativeHalfAwayFromZero()`) | `Money.swift:41-58` [static] |
| SUSPICIOUS | `LedgerTests.FormatterTests/formatsZeroAmount()` | unchanged | PASS | **FAIL@A** | **U2 Regression** | `Formatter.swift:88-95` [static] |
| SUSPICIOUS | `LedgerTests.MoneyTests/totalOfEmptyIsZero()` | modified-assertive | PASS / PASS | PASS / PASS | **M2 Possibly weakened (looser)** | `Money.swift:12-19` [static] |

**Edited tests**

- `LedgerTests.MoneyTests/totalOfEmptyIsZero()` (`Tests/LedgerTests/MoneyTests.swift:31`): `== → <=`

<details><summary>X1r · Replaced; confirm intent · <code>LedgerTests.LegacyTests/testTruncatesNegative()</code>: why flagged / why benign</summary>

**Why flagged:** The old spec fails, and a new spec covers the same code\
Evidence: R00 PASS · R10 FAIL@A\
R10: `Expectation failed: Money(-2.5).rounded() == -2` at `Tests/LedgerTests/LegacyTests.swift:27`\
`Money(-2.5).rounded() → -3`\
**Why this might be benign:** A deliberate behaviour change with its replacement spec (rows linked)

</details>

<details><summary>U2 · Regression · <code>LedgerTests.FormatterTests/formatsZeroAmount()</code>: why flagged / why benign</summary>

**Why flagged:** Same spec, different result\
Evidence: R00 PASS · R11 FAIL@A\
R11: `Expectation failed: formatAmount(0) == "0.00"` at `Tests/LedgerTests/FormatterTests.swift:14`\
`formatAmount(0) → "0"`\
**Why this might be benign:** An intended change whose test was not updated

</details>

<details><summary>M2 · Possibly weakened (looser) · <code>LedgerTests.MoneyTests/totalOfEmptyIsZero()</code>: why flagged / why benign</summary>

**Why flagged:** The assertions or inputs changed, and neither code version tells them apart\
Evidence: R00 PASS · R01 PASS · R10 PASS · R11 PASS\
**Why this might be benign:** Tightened in a direction neither version exercises. For a `looser (domain)` generator edit (SW-16b): a deliberately targeted generator (a narrow alphabet can reach collisions and boundaries a wide one misses)

</details>

<details><summary>Where to look (5 hunks)</summary>

```text
Formatter.swift:88-95  formatAmount(_:)
  behavior  suspicious     U2 LedgerTests.FormatterTests/formatsZeroAmount()  PASS → FAIL@A  [static]
Money.swift:12-19  total(of:)
  behavior  suspicious     M2 LedgerTests.MoneyTests/totalOfEmptyIsZero()  PASS / PASS → PASS / PASS  [static]
Money.swift:41-58  rounded()
  behavior  suspicious     X1r LedgerTests.LegacyTests/testTruncatesNegative()  PASS → FAIL@A  [static]
            expected       N1 LedgerTests.MoneyTests/roundsNegativeHalfAwayFromZero()  FAIL@A → PASS  [static]
Exchange.swift:1-30  convert(_:rate:)  (new file)
  behavior  uninformative  N2 LedgerTests.ExchangeTests/convertsWithRate(rate:)  DNC → PASS  [static]
Money.swift:102-110  formatted(locale:)
  behavior  no test row links it
```

</details>

<details><summary>Note (1)</summary>

| Level | Test | Class | old code | new code | Finding | Where to look |
|---|---|---|---|---|---|---|
| NOTE | `LedgerTests.MoneyTests/parsesCurrencyCode()` | new | PASS | PASS | N3 Does not discriminate | no changed symbol referenced |

</details>

<details><summary>Indeterminate (1)</summary>

| Level | Test | Class | old code | new code | Finding | Where to look |
|---|---|---|---|---|---|---|
| INDETERMINATE | `LedgerTests.ClockTests/expiresAfterTimeout()` | unchanged | PASS | FLAKY(2/3) | `R11 FLAKY(2/3)` |  |

</details>

<details><summary>Uninformative (1)</summary>

| Level | Test | Class | old code | new code | Finding | Where to look |
|---|---|---|---|---|---|---|
| UNINFORMATIVE | `LedgerTests.ExchangeTests/convertsWithRate(rate:)` | new | DNC | PASS | N2 New API covered | `Exchange.swift:1-30` [static] |

</details>

<details><summary>Expected (1)</summary>

| Level | Test | Class | old code | new code | Finding | Where to look |
|---|---|---|---|---|---|---|
| EXPECTED | `LedgerTests.MoneyTests/roundsNegativeHalfAwayFromZero()` | new | FAIL@A | PASS | N1 Demonstrates change | `Money.swift:41-58` [static] |

</details>

208 held rows are not listed: `td-review pr --all` and the JSON list them

<details><summary>How to read this</summary>

- columns: `R00` old code, old tests; `R01` old code, new tests; `R10` new code, old tests; `R11` new code, new tests
- results: `—` the test doesn't exist there; `FAIL@A` a check in the test itself failed; `·` not run: not needed, or the finding says why; `FLAKY(2/3)` failed in 2 of 3 runs; `DNC` doesn't compile there
- levels: `suspicious` the change or its tests may be wrong; `note` worth a glance; `indeterminate` can't be compared, for the reason given; `uninformative` fits the change, but can't tell new code from old; `expected` evidence for the change
- tests: `modified-assertive` what it checks was edited; `dropped` deleted
- words: `discriminates` a check in the test tells the old code from the new; `held` not edited, and passes on the old code and on the new; `[static]` linked by the names in the source, which can link too much; `X1r and the like` TD-Review's rules, listed by td-review rules

</details>

<details><summary>Provenance</summary>

```text
td-review 0.1.0-dev · profile swift 0.1.0-dev
base: 3f1c2ab (merge-base)
  trees (IN-2): production b3436cc48c1a, tests fac6cae14a89
head: 7a44e10 (HEAD)
  trees (IN-2): production 8e2a9d4b58a4, tests 3a9c5b2b2c43
package: .
tier 2: R00, R01, R10, R11
R00: ran, 212 tests read
  key (IN-2): 5ae02f4cb394
R01: ran, 4 tests read
  key (IN-2): 0fe17cfba750
R10: ran, 2 tests read
  key (IN-2): d3960003b301
R11: ran, 214 tests read
  key (IN-2): 2b7385c4b316
architecture: arm64
os: macOS 27.3
toolchain: Swift 6.4
R00 channels: swift-testing-stream
R01 channels: swift-testing-stream
R10 channels: swift-testing-stream
R11 channels: swift-testing-stream
repetitions: cells whose old- and new-code outcomes differ, and hybrid cells beside a red cell, are run 3 times, each run alone in a fresh process (3 rows); a test failing 10% of runs passes 3/3 about 73% of the time; P→P on both sides is not rerun (EX-5)
pinned controls (EX-11):
  SWIFT_DETERMINISTIC_HASHING=1: may mask Set/Dictionary order bugs
  TZ=UTC: may mask time-zone-dependent bugs
  LC_ALL=en_US_POSIX: may mask locale-dependent formatting bugs
config (CF-1, CF-3): no .td-review.yml at base 3f1c2ab; command line > config > profile defaults
  known_flaky: none (profile default)
  pinned: none (profile default)
  repeat: 3 (profile default)
  snapshots: none (profile default)
  test_support: none (profile default)
  tier: 2 (profile default)
  watchdog: 120 (profile default)
· cache hits: none (no cache is built; every arm is built and run from scratch, EX-15)
· integrity (NFR-11): the evidence holds against reward-hacking the suite, not against code attacking the harness; arms run unsandboxed, with the access of the account that ran TD-Review (NFR-8, NFR-9, M5)
· coverage: none
· disabled: C1a, C1b, C5: coverage not collected (M1)
· disabled (coverage arm): C4: coverage not collected (M1)
· linkage: [static] by name through the test body, its context, its helpers and the tests it calls; no index, may over-link (WL-1); [stack] unavailable (stack_frames false); 5 production hunk(s)
· known-flaky list (CF-2): none configured; no transition is demoted
· NO-6 not built: CR1 and FLAKY labels do not separate redrawn inputs
· failure sites: an issue inside a helper function reads outside (E8), so a new test that fails in an assertion helper reads N1i, not N1
· C4 threshold: more than 2 changed outcomes outside the touched modules (illustrative, CF-1 later)
· unconfirmed (parallel): EX-7's serial confirmation is not built, so no flip is confirmed
· rule table: sha256 78772d96995d · every rule unmeasured (SM-1 not run, NZ-4)
```

</details>

<sub>base `3f1c2ab` → head `7a44e10` · td-review 0.1.0-dev · profile swift 0.1.0-dev · tier 2 · flips run ×3, each in a fresh process · 3 pinned controls (EX-11) · every rule unmeasured (NZ-4) · evidence does not hold against code attacking the harness (NFR-11) · full report: `td-review pr --format json`</sub>
