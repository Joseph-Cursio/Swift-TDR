# Crash-rerun cost (M0, issue #19: EX-9, SW-19)

Probe: `Probes/CostStudy/crash-rerun/` (README there). Two real packages of the M0 real-repository run
(`docs/m0-real-repo-run.md`), each copied at its default-branch commit into a new two-commit repository
whose head adds one Swift Testing test that calls `fatalError`; the real `revid pr` runs on it. Not the
M0 corpus.

| Item | Value |
|---|---|
| Machine | Apple M1, 8 cores, 16 GB, macOS 27.3 (26C5047e), APFS, shared with other jobs |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1), swift-driver 1.168.6 |
| revid | release build of HEAD `30354c6` (`.build/release/revid`) |
| Packages | swift-log `b8b0487e6f78` (`LoggingTests`: 172 Swift Testing tests of the target's 182 rows, plus `InMemoryLoggingTests` 10); swift-argument-parser `56a2bc5f22e0` (`ArgumentParserUnitTests`: 244 of 575 Swift Testing tests in seven targets) |
| Variants | `free`: the trap is a free function `revidCrashProbe()`; `first`: `AAACrashProbeTests/traps()` (swift-log only); `pass`: the same free function without the trap (control) |
| Runs | swift-log free 5, first 3, pass 3; argument-parser free 4 (run 1 left out of the medians: its first ~30 s overlapped a stray run of this probe, stopped), pass 3. One run at a time |
| Date and load | 2026-12-02, 09:54–11:03 local. 1-minute load average before/after each run: 1.52–4.42 for the trap runs, 5.0–14.8 for the controls (the machine was shared) |

Figures are seconds of wall time from E94's timing block; "median / p90" with p90 the nearest rank,
which for n=3 is the maximum. n: trap runs 5 (swift-log), 3 (swift-log `first`), 3
(argument-parser); each control 3. "Own tests" is the arm's full-run channel time, cut short in R11
by the trap, so ratios to it are not a cost unit. "R00 whole run" is R00's in-process Swift Testing
run of every target (182 rows for swift-log, 576 for argument-parser), with no trap; it is not the
time of the 100 rerun tests alone. Head B+T is E94's head build+test (R11 resolution + build + own
tests). "s per rerun" is the reruns' seconds ÷ 102, which includes the one "together" run of the
survivors, a slight overestimate of one test run alone.

This is a partial answer to §16 M0's crash-rerun cost: 2 packages (M0 asks for ≥ 10 repositories),
11 counted trap runs, a synthetic trap at the very start of the run, Swift Testing only (XCTest under
`--parallel` already runs one process per test).

## What it shows

- **Every trap here used the whole rerun budget, because 100 or more tests were pending when the
  process died.** Swift Testing runs a test target's tests in one process (one per test bundle: the
  other targets' processes completed), and a `fatalError` at the start of a parallel run left 151–245
  of the target's tests without `testEnded`. EX-9 reran the first 100 of them alone, one `swift test
  --filter '^<runner ID>$'` each, then ran the survivors together once: 102 timed reruns in R11 in
  every run (100 alone + 1 together + the selection run's 1 alone). A trap later in a run, leaving
  fewer than 100 pending, would cost fewer reruns; that was not probed. R01 runs only its selection
  (the new test), so its trap left 1 test pending and cost 1 rerun (1.3–1.7 s).
- **A rerun costs about as much as one `swift test` invocation**: 1.48 s per rerun (p90 1.53, n=5)
  for swift-log, 1.37 (1.40, n=3) for its `first` variant, 1.72 (1.76, n=3) for argument-parser,
  comparable to the 1.3–1.7 s of a one-test selection run in the same arms. SW-19's 0.8 s was the
  trivial probe's. That a rerun is mostly SwiftPM's start-up is an inference from those two figures,
  not a measured breakdown, and SW-19's remark that the cost grows with binary load time was not
  tested (two binaries, no bundle sizes, no no-op `swift test` time).
- **R11's reruns took 151 s (p90 156, n=5) on swift-log and 176 s (p90 179, n=3) on argument-parser**:
  65× (p90 74) and 36× (p90 37) R00's whole Swift Testing run (not the same 100 tests: R00's run
  covers every target, 575 tests on argument-parser), 11.6× (p90 11.9) and 5.6× (p90 5.7) head
  build+test. Reruns were 77 % and 64 % of the whole run.
- **Against the control** (the same new test passing): R11's reruns added 151 s and 176 s, timed
  directly by E94; the whole run went from 38.1 s (p90 38.7, n=3) to 197.9 s (p90 204.7, n=5) on
  swift-log, +160 s, and from 100.2 s (p90 105.6, n=3) to 275.6 s (p90 277.7, n=3) on
  argument-parser, +175 s. The controls ran at load 5–15 against 1.5–4.4 for the trap runs, which
  also inflated their head build+test (argument-parser 38.6–39.9 s against 31.1–32.4 s), so E94's
  multipliers (2.77 → 15.26 and 2.60 → 8.80) are not on a common denominator. Over the trap runs'
  median head build+test the controls read 2.93× (swift-log) and 3.19× (argument-parser). The
  100-test limit caps the added cost at about 100 `swift test` invocations (~140–180 s here) per
  crashed Swift Testing process; a target with more pending tests costs the same and leaves more rows
  UNATTRIBUTED.

## What the cells show

- **`free` (both packages, every run): the trapping test is never rerun in the full run, and CR1 fires
  falsely.** `RunReading` sorts results by `TestKey.description` (`Module.Suite/name()` for a suite
  test, `Module/name()` for a free function), and `.` sorts before `/`, so a module's free functions
  come after all its suite tests. A free function falls past the limit when 100 or more pending tests
  sort before it, which was true in every run here: its R11 full-run cell is UNATTRIBUTED, the 100
  tests rerun alone all passed, and `CrashAttribution.unreproducedCrash` (process died, no alone rerun
  crashed) fired CR1, "R11: a test process crashed; 101 tests rerun alone, none crashed", with the
  UNATTRIBUTED tests as members. That evidence is wrong twice: 71–145 pending tests (the planted one
  among them) were not rerun at all, and the 101 adds the selection run's one alone rerun, which did
  crash (`ChannelPhase.absorb` sums reruns and ORs the flag across the full run and the selection
  batches). The planted row is Indeterminate ("R11 selection-dependent (selection CRASH, full run
  UNATTRIBUTED)", the gate), so N4 ("Red new test: it ships failing") never reads. 70–72 (swift-log)
  and 141–144 (argument-parser) innocent rows read UNATTRIBUTED and count as Indeterminate in the
  headline.
- **`first` (swift-log, every run): the trap is attributed as EX-9 intends.** The planted test is
  CRASH in the full run and in the selection, no CR1, primary N4. Its neighbours past the limit are
  still UNATTRIBUTED: 51–64 rows. So EX-9's acceptance ("its neighbours get real outcomes") holds only
  when a crashed process leaves at most 100 tests pending, and whether a trap is found at all depends
  on where its name sorts.
- **The pre-existing 22 ERROR rows** of argument-parser (`GenerateDoccReferenceTests`,
  `GenerateManualTests`) read ERROR in R00 and R11 in the trap runs and the controls alike, and are
  not caused by the probe.
- **The CRASH cell carries the rerun's console tail**: SwiftPM's "exited with unexpected signal code
  5", the event stream's start lines and `RevidCrashProbeTests.swift:5: Fatal error: planted crash`, i.e.
  the trap's own file and line from stderr. No backtrace (`SWIFT_BACKTRACE` is not set;
  `Probes/CrashProbe`).

### Per run

| Variant | Run | Exit | Wall (s) | Load 1-min before→after | Arm | Own tests (s) | Selection tests (s) | Reruns (n) | Reruns (s) | Repeats (n, s) | Reruns ÷ own tests (cut short) | Reruns ÷ head B+T | Head B+T (s) | Total (s) | Multiplier |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-log | 1 | 0 | 201.2 | 2.29→3.16 | R01 | 1.68 | 0.00 | 1 | 1.3 | 2, 2.9 | 0.8 | 0.10 | 13.0 | 197.9 | 15.26 |
| swift-log | 1 | 0 | 201.2 | 2.29→3.16 | R11 | 1.88 | 1.28 | 102 | 150.9 | 2, 2.9 | 80.2 | 11.64 | 13.0 | 197.9 | 15.26 |
| swift-log | 2 | 0 | 185.7 | 2.39→2.66 | R01 | 1.67 | 0.00 | 1 | 1.3 | 2, 2.6 | 0.8 | 0.10 | 12.8 | 182.5 | 14.23 |
| swift-log | 2 | 0 | 185.7 | 2.39→2.66 | R11 | 1.68 | 1.66 | 102 | 136.9 | 2, 2.5 | 81.6 | 10.67 | 12.8 | 182.5 | 14.23 |
| swift-log | 3 | 0 | 200.0 | 2.66→2.05 | R01 | 1.71 | 0.00 | 1 | 1.5 | 2, 2.8 | 0.9 | 0.11 | 13.0 | 197.6 | 15.18 |
| swift-log | 3 | 0 | 200.0 | 2.66→2.05 | R11 | 1.89 | 1.49 | 102 | 149.9 | 2, 3.0 | 79.2 | 11.52 | 13.0 | 197.6 | 15.18 |
| swift-log | 4 | 0 | 206.2 | 2.05→2.24 | R01 | 1.72 | 0.00 | 1 | 1.5 | 2, 3.0 | 0.9 | 0.12 | 13.0 | 203.2 | 15.61 |
| swift-log | 4 | 0 | 206.2 | 2.05→2.24 | R11 | 1.70 | 1.51 | 102 | 155.4 | 2, 3.0 | 91.5 | 11.94 | 13.0 | 203.2 | 15.61 |
| swift-log | 5 | 0 | 207.7 | 2.24→2.38 | R01 | 1.73 | 0.00 | 1 | 1.5 | 2, 2.8 | 0.9 | 0.11 | 13.3 | 204.7 | 15.37 |
| swift-log | 5 | 0 | 207.7 | 2.24→2.38 | R11 | 2.15 | 1.50 | 102 | 156.2 | 2, 3.0 | 72.7 | 11.73 | 13.3 | 204.7 | 15.37 |
| swift-log-first | 1 | 0 | 188.9 | 3.66→3.25 | R01 | 1.67 | 0.00 | 1 | 1.3 | 2, 2.6 | 0.8 | 0.10 | 12.7 | 185.8 | 14.58 |
| swift-log-first | 1 | 0 | 188.9 | 3.66→3.25 | R11 | 1.67 | 1.28 | 102 | 140.2 | 2, 2.6 | 84.1 | 11.00 | 12.7 | 185.8 | 14.58 |
| swift-log-first | 2 | 0 | 189.4 | 3.25→2.19 | R01 | 1.67 | 0.00 | 1 | 1.3 | 2, 2.6 | 0.8 | 0.10 | 13.0 | 186.3 | 14.33 |
| swift-log-first | 2 | 0 | 189.4 | 3.25→2.19 | R11 | 1.69 | 1.28 | 102 | 139.6 | 2, 2.9 | 82.8 | 10.75 | 13.0 | 186.3 | 14.33 |
| swift-log-first | 3 | 0 | 192.4 | 2.19→1.52 | R01 | 1.67 | 0.00 | 1 | 1.7 | 2, 2.6 | 1.0 | 0.13 | 13.2 | 189.4 | 14.31 |
| swift-log-first | 3 | 0 | 192.4 | 2.19→1.52 | R11 | 1.88 | 1.66 | 102 | 142.8 | 2, 2.6 | 75.9 | 10.79 | 13.2 | 189.4 | 14.31 |
| swift-log-pass | 1 | 0 | 41.1 | 8.10→6.64 | R01 | 1.75 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 13.8 | 38.1 | 2.77 |
| swift-log-pass | 1 | 0 | 41.1 | 8.10→6.64 | R11 | 2.17 | 1.52 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 13.8 | 38.1 | 2.77 |
| swift-log-pass | 2 | 0 | 41.4 | 6.64→5.51 | R01 | 1.72 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 13.6 | 38.7 | 2.84 |
| swift-log-pass | 2 | 0 | 41.4 | 6.64→5.51 | R11 | 2.14 | 1.55 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 13.6 | 38.7 | 2.84 |
| swift-log-pass | 3 | 0 | 40.7 | 5.51→5.02 | R01 | 1.70 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 13.9 | 38.1 | 2.73 |
| swift-log-pass | 3 | 0 | 40.7 | 5.51→5.02 | R11 | 2.30 | 1.28 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 13.9 | 38.1 | 2.73 |
| swift-argument-parser | 1 | 0 | 279.0 | 2.38→4.42 | R01 | 2.75 | 0.00 | 1 | 1.7 | 2, 3.4 | 0.6 | 0.05 | 33.6 | 275.6 | 8.21 |
| swift-argument-parser | 1 | 0 | 279.0 | 2.38→4.42 | R11 | 4.16 | 1.71 | 102 | 174.6 | 2, 3.4 | 42.0 | 5.20 | 33.6 | 275.6 | 8.21 |
| swift-argument-parser | 2 | 0 | 281.6 | 4.42→2.33 | R01 | 2.74 | 0.00 | 1 | 1.7 | 2, 3.4 | 0.6 | 0.05 | 31.4 | 277.7 | 8.84 |
| swift-argument-parser | 2 | 0 | 281.6 | 4.42→2.33 | R11 | 3.95 | 1.70 | 102 | 179.1 | 2, 3.4 | 45.3 | 5.70 | 31.4 | 277.7 | 8.84 |
| swift-argument-parser | 3 | 0 | 279.5 | 2.33→3.34 | R01 | 2.72 | 0.00 | 1 | 1.7 | 2, 3.4 | 0.6 | 0.05 | 32.4 | 275.6 | 8.5 |
| swift-argument-parser | 3 | 0 | 279.5 | 2.33→3.34 | R11 | 4.63 | 1.69 | 102 | 175.5 | 2, 3.4 | 37.9 | 5.41 | 32.4 | 275.6 | 8.5 |
| swift-argument-parser | 4 | 0 | 277.8 | 3.23→3.66 | R01 | 2.66 | 0.00 | 1 | 1.7 | 2, 3.3 | 0.6 | 0.05 | 31.1 | 273.9 | 8.8 |
| swift-argument-parser | 4 | 0 | 277.8 | 3.23→3.66 | R11 | 4.18 | 1.66 | 102 | 173.0 | 2, 3.3 | 41.4 | 5.56 | 31.1 | 273.9 | 8.8 |
| swift-argument-parser-pass | 1 | 0 | 103.3 | 5.02→6.82 | R01 | 2.90 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 39.6 | 99.8 | 2.52 |
| swift-argument-parser-pass | 1 | 0 | 103.3 | 5.02→6.82 | R11 | 4.90 | 1.66 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 39.6 | 99.8 | 2.52 |
| swift-argument-parser-pass | 2 | 0 | 103.8 | 6.82→14.78 | R01 | 2.68 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 38.6 | 100.2 | 2.6 |
| swift-argument-parser-pass | 2 | 0 | 103.8 | 6.82→14.78 | R11 | 4.73 | 1.66 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 38.6 | 100.2 | 2.6 |
| swift-argument-parser-pass | 3 | 0 | 109.5 | 14.78→8.13 | R01 | 3.08 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 39.9 | 105.6 | 2.65 |
| swift-argument-parser-pass | 3 | 0 | 109.5 | 14.78→8.13 | R11 | 4.70 | 2.49 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 39.9 | 105.6 | 2.65 |

### Medians and p90 (nearest rank) per variant

Left out of the medians: swift-argument-parser.1.

| Variant | Arm | n | Reruns (n) | Reruns (s) | s per rerun | Own tests (s) | Reruns ÷ own tests (cut short) | R00 whole Swift Testing run, no crash (s) | Reruns ÷ R00 whole run | Reruns ÷ head B+T |
|---|---|---|---|---|---|---|---|---|---|---|
| swift-log | R01 | 5 | 1.00 / 1.00 | 1.49 / 1.51 | 1.49 / 1.51 | 1.71 / 1.73 | 0.87 / 0.88 | 2.29 / 2.55 | 0.62 / 0.72 | 0.11 / 0.12 |
| swift-log | R11 | 5 | 102.00 / 102.00 | 150.94 / 156.18 | 1.48 / 1.53 | 1.88 / 2.15 | 80.16 / 91.49 | 2.29 / 2.55 | 65.36 / 73.57 | 11.64 / 11.94 |
| swift-log-first | R01 | 3 | 1.00 / 1.00 | 1.28 / 1.66 | 1.28 / 1.66 | 1.67 / 1.67 | 0.76 / 0.99 | 2.31 / 2.53 | 0.61 / 0.72 | 0.10 / 0.13 |
| swift-log-first | R11 | 3 | 102.00 / 102.00 | 140.20 / 142.85 | 1.37 / 1.40 | 1.69 / 1.88 | 82.77 / 84.10 | 2.31 / 2.53 | 61.97 / 67.02 | 10.79 / 11.00 |
| swift-log-pass | R01 | 3 | 0.00 / 0.00 | 0.00 / 0.00 | – | 1.72 / 1.75 | 0.00 / 0.00 | 2.13 / 2.15 | 0.00 / 0.00 | 0.00 / 0.00 |
| swift-log-pass | R11 | 3 | 0.00 / 0.00 | 0.00 / 0.00 | – | 2.17 / 2.30 | 0.00 / 0.00 | 2.13 / 2.15 | 0.00 / 0.00 | 0.00 / 0.00 |
| swift-argument-parser | R01 | 3 | 1.00 / 1.00 | 1.70 / 1.71 | 1.70 / 1.71 | 2.72 / 2.74 | 0.62 / 0.63 | 4.96 / 4.98 | 0.35 / 0.35 | 0.05 / 0.05 |
| swift-argument-parser | R11 | 3 | 102.00 / 102.00 | 175.54 / 179.07 | 1.72 / 1.76 | 4.18 / 4.63 | 41.43 / 45.35 | 4.96 / 4.98 | 36.12 / 36.59 | 5.56 / 5.70 |
| swift-argument-parser-pass | R01 | 3 | 0.00 / 0.00 | 0.00 / 0.00 | – | 2.90 / 3.08 | 0.00 / 0.00 | 4.70 / 4.71 | 0.00 / 0.00 | 0.00 / 0.00 |
| swift-argument-parser-pass | R11 | 3 | 0.00 / 0.00 | 0.00 / 0.00 | – | 4.73 / 4.90 | 0.00 / 0.00 | 4.70 / 4.71 | 0.00 / 0.00 | 0.00 / 0.00 |

| Variant | n | Head B+T (s) | Total (s) | Wall (s) | Multiplier (total ÷ head B+T) | Reruns' share of total |
|---|---|---|---|---|---|---|
| swift-log | 5 | 13.02 / 13.32 | 197.88 / 204.74 | 201.20 / 207.70 | 15.26 / 15.61 | 0.77 / 0.77 |
| swift-log-first | 3 | 12.99 / 13.24 | 186.26 / 189.43 | 189.40 / 192.40 | 14.33 / 14.58 | 0.76 / 0.76 |
| swift-log-pass | 3 | 13.75 / 13.94 | 38.14 / 38.69 | 41.10 / 41.40 | 2.77 / 2.84 | 0.00 / 0.00 |
| swift-argument-parser | 3 | 31.41 / 32.44 | 275.60 / 277.67 | 279.50 / 281.60 | 8.80 / 8.84 | 0.64 / 0.65 |
| swift-argument-parser-pass | 3 | 39.56 / 39.86 | 100.23 / 105.62 | 103.80 / 109.50 | 2.60 / 2.65 | 0.00 / 0.00 |

### Cells

| Variant | Run | Planted test R00 / R01 / R10 / R11 | Primary | Other rows R11 | Other rows R01 | CR1 | Warnings |
|---|---|---|---|---|---|---|---|
| swift-log | 1 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | PASS 111, UNATTRIBUTED 71 | NOT-MEANINGFUL 182 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 72 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log | 2 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | PASS 110, UNATTRIBUTED 72 | NOT-MEANINGFUL 182 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 73 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log | 3 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | PASS 112, UNATTRIBUTED 70 | NOT-MEANINGFUL 182 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 71 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log | 4 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | PASS 110, UNATTRIBUTED 72 | NOT-MEANINGFUL 182 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 73 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log | 5 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | PASS 110, UNATTRIBUTED 72 | NOT-MEANINGFUL 182 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 73 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log-first | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 131, UNATTRIBUTED 51 | NOT-MEANINGFUL 182 | none | R11: 51 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log-first | 2 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 118, UNATTRIBUTED 64 | NOT-MEANINGFUL 182 | none | R11: 64 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log-first | 3 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 125, UNATTRIBUTED 57 | NOT-MEANINGFUL 182 | none | R11: 57 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-log-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log-pass | 2 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log-pass | 3 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-argument-parser | 1 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | ERROR 22, PASS 409, UNATTRIBUTED 144 | NOT-MEANINGFUL 575 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 145 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-argument-parser | 2 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | ERROR 22, PASS 409, UNATTRIBUTED 144 | NOT-MEANINGFUL 575 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 145 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-argument-parser | 3 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | ERROR 22, PASS 411, UNATTRIBUTED 142 | NOT-MEANINGFUL 575 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 143 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-argument-parser | 4 | ABSENT / CRASH / ABSENT / CRASH (full run: UNATTRIBUTED) | gate | ERROR 22, PASS 412, UNATTRIBUTED 141 | NOT-MEANINGFUL 575 | R11: a test process crashed; 101 tests rerun alone, none crashed | R11: 142 tests left without an outcome were not rerun (limit 100): UNATTRIBUTED |
| swift-argument-parser-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | ERROR 22, PASS 553 | NOT-MEANINGFUL 575 | none | none |
| swift-argument-parser-pass | 2 | ABSENT / PASS / ABSENT / PASS | N3 | ERROR 22, PASS 553 | NOT-MEANINGFUL 575 | none | none |
| swift-argument-parser-pass | 3 | ABSENT / PASS / ABSENT / PASS | N3 | ERROR 22, PASS 553 | NOT-MEANINGFUL 575 | none | none |

## After E101

The three trap variants re-measured with E101's reruns (`docs/execution-decisions.md`, E101): a release
build of the E101 working tree on `227c27c`, the same two-commit repositories and scripts, n = 3 per
variant, one run at a time, 2026-12-02 18:08–18:20 local, 1-minute load 4.7–11.6. The controls were not
rerun (no crash, so E101 does not touch them). R11's "Reruns (n)" counts every rerun process (alone,
half and together) plus the selection run's one alone rerun. The tables are
`summarize.py OUT swift-log swift-log-first swift-argument-parser`, no run left out. In these runs no suspect went
without an alone run, nothing was held and every half fit one `--filter`, so E101's later changes to
those cases (the kept process for suspects never run alone, holds whose suspects were never run alone,
halving that counts chunks) would not change them.

### Per run

| Variant | Run | Exit | Wall (s) | Load 1-min before→after | Arm | Own tests (s) | Selection tests (s) | Reruns (n) | Reruns (s) | Repeats (n, s) | Reruns ÷ own tests (cut short) | Reruns ÷ head B+T | Head B+T (s) | Total (s) | Multiplier |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-log | 1 | 0 | 67.6 | 4.71→6.98 | R01 | 1.70 | 0.00 | 1 | 1.5 | 2, 2.9 | 0.9 | 0.09 | 15.6 | 63.9 | 4.11 |
| swift-log | 1 | 0 | 67.6 | 4.71→6.98 | R11 | 2.11 | 1.68 | 6 | 9.8 | 2, 3.1 | 4.6 | 0.63 | 15.6 | 63.9 | 4.11 |
| swift-log | 2 | 0 | 63.3 | 6.98→11.53 | R01 | 1.68 | 0.00 | 1 | 1.7 | 2, 3.1 | 1.0 | 0.11 | 15.4 | 59.6 | 3.88 |
| swift-log | 2 | 0 | 63.3 | 6.98→11.53 | R11 | 1.67 | 1.68 | 4 | 7.2 | 2, 3.4 | 4.3 | 0.47 | 15.4 | 59.6 | 3.88 |
| swift-log | 3 | 0 | 60.1 | 11.53→7.76 | R01 | 1.67 | 0.00 | 1 | 1.7 | 2, 3.0 | 1.0 | 0.11 | 14.7 | 56.7 | 3.85 |
| swift-log | 3 | 0 | 60.1 | 11.53→7.76 | R11 | 1.70 | 1.66 | 4 | 6.7 | 2, 2.9 | 4.0 | 0.46 | 14.7 | 56.7 | 3.85 |
| swift-log-first | 1 | 0 | 62.8 | 7.76→6.07 | R01 | 1.69 | 0.00 | 1 | 1.3 | 2, 2.6 | 0.8 | 0.10 | 13.2 | 59.6 | 4.52 |
| swift-log-first | 1 | 0 | 62.8 | 7.76→6.07 | R11 | 1.69 | 1.28 | 10 | 15.1 | 2, 2.6 | 8.9 | 1.14 | 13.2 | 59.6 | 4.52 |
| swift-log-first | 2 | 0 | 62.8 | 6.07→5.34 | R01 | 1.68 | 0.00 | 1 | 1.3 | 2, 3.3 | 0.8 | 0.10 | 12.8 | 59.5 | 4.64 |
| swift-log-first | 2 | 0 | 62.8 | 6.07→5.34 | R11 | 1.69 | 1.66 | 10 | 14.2 | 2, 2.9 | 8.4 | 1.11 | 12.8 | 59.5 | 4.64 |
| swift-log-first | 3 | 0 | 60.7 | 5.34→7.88 | R01 | 1.67 | 0.00 | 1 | 1.7 | 2, 2.9 | 1.0 | 0.13 | 12.8 | 57.5 | 4.48 |
| swift-log-first | 3 | 0 | 60.7 | 5.34→7.88 | R11 | 1.67 | 1.29 | 9 | 13.0 | 2, 2.6 | 7.8 | 1.01 | 12.8 | 57.5 | 4.48 |
| swift-argument-parser | 1 | 0 | 116.9 | 6.90→6.49 | R01 | 2.72 | 0.00 | 1 | 1.7 | 2, 3.4 | 0.6 | 0.05 | 32.7 | 112.7 | 3.44 |
| swift-argument-parser | 1 | 0 | 116.9 | 6.90→6.49 | R11 | 4.13 | 1.71 | 9 | 16.2 | 2, 3.4 | 3.9 | 0.49 | 32.7 | 112.7 | 3.44 |
| swift-argument-parser | 2 | 0 | 115.9 | 6.49→11.42 | R01 | 2.52 | 0.00 | 1 | 1.7 | 2, 3.4 | 0.7 | 0.05 | 32.6 | 111.7 | 3.42 |
| swift-argument-parser | 2 | 0 | 115.9 | 6.49→11.42 | R11 | 4.20 | 1.71 | 8 | 14.9 | 2, 3.4 | 3.5 | 0.46 | 32.6 | 111.7 | 3.42 |
| swift-argument-parser | 3 | 0 | 119.4 | 11.42→11.63 | R01 | 2.71 | 0.00 | 1 | 1.7 | 2, 3.4 | 0.6 | 0.05 | 33.0 | 115.1 | 3.49 |
| swift-argument-parser | 3 | 0 | 119.4 | 11.42→11.63 | R11 | 3.97 | 1.71 | 8 | 15.1 | 2, 3.4 | 3.8 | 0.46 | 33.0 | 115.1 | 3.49 |

### Medians and p90 (nearest rank) per variant

| Variant | Arm | n | Reruns (n) | Reruns (s) | s per rerun | Own tests (s) | Reruns ÷ own tests (cut short) | R00 whole Swift Testing run, no crash (s) | Reruns ÷ R00 whole run | Reruns ÷ head B+T |
|---|---|---|---|---|---|---|---|---|---|---|
| swift-log | R01 | 3 | 1.00 / 1.00 | 1.66 / 1.67 | 1.66 / 1.67 | 1.68 / 1.70 | 0.99 / 1.00 | 2.29 / 2.69 | 0.73 / 0.80 | 0.11 / 0.11 |
| swift-log | R11 | 3 | 4.00 / 6.00 | 7.18 / 9.75 | 1.68 / 1.80 | 1.70 / 2.11 | 4.30 / 4.63 | 2.29 / 2.69 | 3.24 / 3.62 | 0.47 / 0.63 |
| swift-log-first | R01 | 3 | 1.00 / 1.00 | 1.28 / 1.66 | 1.28 / 1.66 | 1.68 / 1.69 | 0.77 / 1.00 | 2.09 / 2.10 | 0.61 / 0.80 | 0.10 / 0.13 |
| swift-log-first | R11 | 3 | 10.00 / 10.00 | 14.20 / 15.07 | 1.44 / 1.51 | 1.69 / 1.69 | 8.43 / 8.91 | 2.09 / 2.10 | 6.79 / 7.19 | 1.11 / 1.14 |
| swift-argument-parser | R01 | 3 | 1.00 / 1.00 | 1.70 / 1.71 | 1.70 / 1.71 | 2.71 / 2.72 | 0.63 / 0.68 | 4.70 / 4.82 | 0.36 / 0.37 | 0.05 / 0.05 |
| swift-argument-parser | R11 | 3 | 8.00 / 9.00 | 15.10 / 16.18 | 1.86 / 1.89 | 4.13 / 4.20 | 3.80 / 3.92 | 4.70 / 4.82 | 3.23 / 3.45 | 0.46 / 0.49 |

| Variant | n | Head B+T (s) | Total (s) | Wall (s) | Multiplier (total ÷ head B+T) | Reruns' share of total |
|---|---|---|---|---|---|---|
| swift-log | 3 | 15.39 / 15.57 | 59.64 / 63.94 | 63.30 / 67.60 | 3.88 / 4.11 | 0.15 / 0.18 |
| swift-log-first | 3 | 12.83 / 13.17 | 59.48 / 59.59 | 62.80 / 62.80 | 4.52 / 4.64 | 0.26 / 0.27 |
| swift-argument-parser | 3 | 32.75 / 32.96 | 112.71 / 115.11 | 116.90 / 119.40 | 3.44 / 3.49 | 0.15 / 0.16 |

### Cells

| Variant | Run | Planted test R00 / R01 / R10 / R11 | Primary | Other rows R11 | Other rows R01 | CR1 | Warnings |
|---|---|---|---|---|---|---|---|
| swift-log | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log | 2 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log | 3 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log-first | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log-first | 2 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-log-first | 3 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 182 | NOT-MEANINGFUL 182 | none | none |
| swift-argument-parser | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | ERROR 22, PASS 553 | NOT-MEANINGFUL 575 | none | none |
| swift-argument-parser | 2 | ABSENT / CRASH / ABSENT / CRASH | N4 | ERROR 22, PASS 553 | NOT-MEANINGFUL 575 | none | none |
| swift-argument-parser | 3 | ABSENT / CRASH / ABSENT / CRASH | N4 | ERROR 22, PASS 553 | NOT-MEANINGFUL 575 | none | none |
