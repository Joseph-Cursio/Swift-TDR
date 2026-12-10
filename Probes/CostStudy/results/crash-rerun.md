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

## Eleven tuning-1 packages (VM): late traps and fewer than 100 pending

EX-9 with E101's reruns on 11 more packages, with the trap at the start of the run (`free`), part way through
(`mid`) and after every other test of its target has ended (`late`). Probe: `crash-vm.sh` (README there), run
in the Tart VM `revid-corpus` because building and testing the packages runs third-party code; list
`crash-vm.tsv`; raw outputs `crash-vm-meta.txt` and `crash-vm-{runs,streams,delays}.tsv`. The per-package table is
`vm-table.py OUT`, the per-run and cells tables `summarize.py OUT` (every label, none left out).

| Item | Value |
|---|---|
| Machine | Tart VM `revid-corpus` on the Apple M1 host: 6 vCPUs, 10 GiB, guest macOS 27.0 (26A428); the guest's own warm SwiftPM caches; one `revid pr` at a time |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1), swift-driver 1.168.6 |
| revid | release build of `330f04a` in the guest (binary SHA-256 `8139f525…`) |
| Packages | tuning-1 PRs whose two sides build without repair (`build.json` `builds`), one per repository: of the 19 repositories with Swift Testing tests, the 13 with the most `@Test` declarations in one test target, less apple/swift-homomorphic-encryption (its debug tests take thousands of seconds) and dsward2/LiveAudioServer (it pins the swift-testing package 0.99.0, whose event stream revid does not read, SW-2). 37–385 declarations in the chosen target. Each copied at the PR's landed head into a two-commit repository whose head adds the planted free function `revidCrashProbe()` to that target, run with the corpus build's cutoff and `docs/corpus/revid.yml`, `--tier 2` |
| Variants | `pass` (control: the planted test passes), `free` (traps at once), `mid` (in R11's full run sleeps to about the middle of the control's target segment, then traps), `late` (sleeps until the control's segment is over, plus 5 s, then traps). Filtered runs (reruns, selections, repeats) trap at once. `mid` ran only where the control's segment lasted at least 0.5 s (2 packages; the other 9 segments took 0.006–0.469 s) |
| Runs | 35, n = 1 per package and variant (so no medians per package); every run exit 0 |
| Date and load | 2026-12-10, 21:47–23:04 UTC. 1-minute load in the guest before/after each run 0.98–5.02, except the first three (swift-semantic-string `pass`, `free`, `late`: 62.1→26.3→10.5→5.0, the guest's boot settling) |

Where the trap fired is read from R11's full-run event stream (`streams.py`), not taken from the variant
name: every `late` run had the planted test as the only test running and none unstarted (11 of 11), and both
`mid` runs had 2 running and none unstarted. "Running / not started" counts the planted target's segment only.

### What it shows

- **The rerun count follows E101's rule in all 24 trap runs, and it depends on how many tests were running,
  not on how many were pending.** With at most 8 running, R11's rerun processes are the running tests alone,
  plus one together run when the pool is not empty (tests not started, and suspects that finished alone),
  plus one for the selection run's crash (R11 reruns R01's selection as its pure partner, EX-6): `free`
  2–10, `mid` 4, `late` 2. Yashima `free` had 19 running: halved into 10 and 9 (2 processes); the 10-half
  crashed with 8 of them running, which ran alone (8); then the pool (1) and the selection (1), 12 in all.
  swift-semantic-string's R01 is HARNESS-INCOMPATIBLE (SW-9: its manifest reads files), so R11 has no
  selection to rerun there: 2 (`free`) and 1 (`late`). The pending count (running + not started) does not
  drive the cost, because the pool runs together, one process per `--filter` chunk (one chunk in every run
  here): swift-semantic-string `free` left 386 pending and
  cost 2 processes, Yashima `free` left 92 and cost 12.
- **A late trap costs 2 rerun processes in R11 and 1 in R01 (1 and none on swift-semantic-string): 10.9–14.0 s
  in R11 (4.7 s on swift-semantic-string), 0.16–0.52× head build+test (median 0.36); all arms' reruns are 14 % of the whole run (median).** A trap
  at the start costs 10.0–73.2 s in R11 (median 49.1), 0.41–3.17× head build+test (median 1.31), 32 % of
  the run; the two `mid` runs 26.2 and 26.5 s (0.89× and 1.04×).
- **Fewer than 100 pending:** every `late` and `mid` run (1–2 pending) and four `free` runs (Yashima 92,
  swift-sion 63, swift-interaction 38, MaxVol 38 pending) left fewer than 100 tests pending, and their
  costs fall in the ranges above; nothing changes at 100, since E101 has no per-test limit (no budget of 100
  rerun processes was approached: E101 gives each runner call its own, the full run and each selection run,
  and the most one call used was 11, Yashima's R11 full run; the most in one `revid pr` run was 13, 12 in R11
  and 1 in R01).
- **A rerun process costs about one `swift test` invocation in this VM, 6.38 s (median of the 46 arms' seconds per
  rerun process, R11 and R01 across the trap runs, 125 processes; per arm 4.69–7.56; E94 records no
  single-process times)**, about 4× the host's 1.3–1.9 s per process (R11 and R01) of "After E101". In the same arms a
  one-test selection run took 5.4–7.1 s (R11, the 32 runs that had one), and so did the whole Swift Testing
  run of the seven packages with no XCTest tests and a segment under 0.5 s (5.7–7.1 s, controls' R11), so
  this is the VM's cost of a `swift test` invocation, not the packages' tests (an inference from those
  figures, not a measured breakdown); whether the VM, the guest's macOS 27.0 or the shared M1 explains the
  4× is not measured. Reruns are therefore about 6.4 s × processes here.
- **Against the control:** whole runs grew by +5.9 to +102.8 s (median +78.0) with a `free` trap and by +6.7
  to +53.8 s (median +45.1) with a `late` one. The difference is not reruns alone: EX-5 repeats the planted
  row twice on R01 and on R11 (11–15 s per arm), R01 reruns its selection's crash (5.5–7.6 s), and a `late`
  trap's R11 full run sleeps 5.0–6.9 s before it traps. swift-semantic-string grows least (+5.9, +6.7 s)
  because its R01 is gated, so there is no selection, no R01 rerun and no repeat. E94's multiplier (total ÷
  head build+test): control median 2.93 (2.34–3.33), `late` 3.91 (2.13–4.52), `free` 5.17 (2.53–7.58).

### What the cells show

In every trap run the planted test is CRASH in R11 (and in R01 except swift-semantic-string, where R01 is
gated), and the primary is N4; the controls read N3 (H1 for swift-semantic-string: its R01 is gated). No
other row changed between a package's control and its trap runs: R11's other rows are PASS (plus
swift-semantic-string's one FAIL, already in its control). No cell is UNATTRIBUTED, CR1 does not fire (C3,
a test-only PR, is the only run finding in all 35 reports), every arm in the header records
`unreproduced_crash: false`, and neither the header nor any arm has a warning.

### Per package

Seconds from E94's block. "Rule": the count of R11 rerun processes E101's rule gives from the stream (see
above). "− control": the whole run minus the package's control's.

| Package | Variant | Tests in segment | Running / not started at the crash | R11 rerun processes (rule) | R11 reruns (s) | s per process | R01 reruns (n, s) | Reruns ÷ head B+T | Whole run (s) | − control (s) | Multiplier |
|---|---|---|---|---|---|---|---|---|---|---|---|
| MxIris-Reverse-Engineering-swift-semantic-string-1 | control | 386 | – | 0 | 0 | – | 0 | – | 55.7 | – | 2.34 |
| MxIris-Reverse-Engineering-swift-semantic-string-1 | free | 386 | 1 / 385 | 2 (2) | 10.0 | 4.98 | 0, 0.0 | 0.41 | 61.7 | +5.9 | 2.53 |
| MxIris-Reverse-Engineering-swift-semantic-string-1 | late | 386 | 1 / 0 | 1 (1) | 4.7 | 4.69 | 0, 0.0 | 0.16 | 62.4 | +6.7 | 2.13 |
| rryam-MusadoraKit-107 | control | 192 | – | 0 | 0 | – | 0 | – | 85.4 | – | 2.69 |
| rryam-MusadoraKit-107 | free | 192 | 2 / 190 | 4 (4) | 26.5 | 6.64 | 1, 6.6 | 0.92 | 141.9 | +56.5 | 4.90 |
| rryam-MusadoraKit-107 | mid | 192 | 2 / 0 | 4 (4) | 26.2 | 6.55 | 1, 6.7 | 0.89 | 144.6 | +59.1 | 4.89 |
| rryam-MusadoraKit-107 | late | 192 | 1 / 0 | 2 (2) | 12.4 | 6.18 | 1, 6.9 | 0.35 | 136.6 | +51.2 | 3.84 |
| Outdooractive-gis-tools-csv-6 | control | 182 | – | 0 | 0 | – | 0 | – | 82.9 | – | 3.29 |
| Outdooractive-gis-tools-csv-6 | free | 182 | 1 / 181 | 3 (3) | 18.4 | 6.14 | 1, 6.1 | 0.74 | 123.7 | +40.8 | 4.97 |
| Outdooractive-gis-tools-csv-6 | late | 182 | 1 / 0 | 2 (2) | 12.9 | 6.43 | 1, 6.6 | 0.42 | 123.9 | +41.0 | 4.08 |
| searlsco-splint-55 | control | 179 | – | 0 | 0 | – | 0 | – | 60.6 | – | 3.12 |
| searlsco-splint-55 | free | 179 | 4 / 175 | 6 (6) | 35.4 | 5.89 | 1, 6.4 | 1.84 | 126.5 | +65.9 | 6.57 |
| searlsco-splint-55 | late | 179 | 1 / 0 | 2 (2) | 13.1 | 6.55 | 1, 6.0 | 0.51 | 111.7 | +51.1 | 4.34 |
| drewmccormack-Forked-27 | control | 149 | – | 0 | 0 | – | 0 | – | 150.7 | – | 2.65 |
| drewmccormack-Forked-27 | free | 149 | 8 / 141 | 10 (10) | 72.4 | 7.24 | 1, 7.2 | 1.28 | 250.2 | +99.5 | 4.43 |
| drewmccormack-Forked-27 | late | 149 | 1 / 0 | 2 (2) | 14.0 | 6.99 | 1, 7.1 | 0.22 | 200.9 | +50.2 | 3.18 |
| wickwirew-PureSQL-13 | control | 117 | – | 0 | 0 | – | 0 | – | 170.8 | – | 2.47 |
| wickwirew-PureSQL-13 | free | 117 | 7 / 110 | 9 (9) | 58.7 | 6.52 | 1, 6.7 | 0.91 | 249.4 | +78.6 | 3.87 |
| wickwirew-PureSQL-13 | late | 117 | 1 / 0 | 2 (2) | 13.2 | 6.62 | 1, 6.1 | 0.18 | 212.9 | +42.1 | 2.88 |
| openflocon-FloconSwift-30 | control | 115 | – | 0 | 0 | – | 0 | – | 73.7 | – | 3.02 |
| openflocon-FloconSwift-30 | free | 115 | 3 / 111 | 5 (5) | 31.7 | 6.33 | 1, 5.5 | 1.31 | 133.7 | +60.0 | 5.51 |
| openflocon-FloconSwift-30 | late | 115 | 1 / 0 | 2 (2) | 11.0 | 5.48 | 1, 5.7 | 0.38 | 116.2 | +42.5 | 3.98 |
| KoichiroKAMADA-Yashima-15 | control | 100 | – | 0 | 0 | – | 0 | – | 72.5 | – | 2.93 |
| KoichiroKAMADA-Yashima-15 | free | 100 | 19 / 73 | 12 (halved) | 73.2 | 6.10 | 1, 5.8 | 3.17 | 175.3 | +102.8 | 7.58 |
| KoichiroKAMADA-Yashima-15 | mid | 100 | 2 / 0 | 4 (4) | 26.5 | 6.61 | 1, 5.7 | 1.04 | 131.2 | +58.8 | 5.16 |
| KoichiroKAMADA-Yashima-15 | late | 100 | 1 / 0 | 2 (2) | 10.9 | 5.47 | 1, 6.2 | 0.36 | 117.6 | +45.1 | 3.91 |
| dankogai-swift-sion-13 | control | 63 | – | 0 | 0 | – | 0 | – | 64.4 | – | 3.18 |
| dankogai-swift-sion-13 | free | 63 | 6 / 57 | 8 (8) | 49.1 | 6.14 | 1, 6.0 | 2.25 | 146.5 | +82.1 | 6.72 |
| dankogai-swift-sion-13 | late | 63 | 1 / 0 | 2 (2) | 12.4 | 6.21 | 1, 5.8 | 0.45 | 118.2 | +53.8 | 4.27 |
| Ryu0118-swift-interaction-2 | control | 39 | – | 0 | 0 | – | 0 | – | 69.2 | – | 3.33 |
| Ryu0118-swift-interaction-2 | free | 39 | 6 / 32 | 8 (8) | 51.9 | 6.48 | 1, 6.3 | 2.52 | 147.2 | +78.0 | 7.16 |
| Ryu0118-swift-interaction-2 | late | 39 | 1 / 0 | 2 (2) | 13.0 | 6.51 | 1, 6.0 | 0.52 | 113.9 | +44.7 | 4.52 |
| gaelic-ghost-MaxVol-4 | control | 38 | – | 0 | 0 | – | 0 | – | 97.6 | – | 2.93 |
| gaelic-ghost-MaxVol-4 | free | 38 | 5 / 33 | 7 (7) | 49.8 | 7.12 | 1, 7.6 | 1.44 | 179.2 | +81.6 | 5.17 |
| gaelic-ghost-MaxVol-4 | late | 38 | 1 / 0 | 2 (2) | 14.0 | 6.99 | 1, 6.7 | 0.34 | 151.2 | +53.6 | 3.62 |

### Per run

| Variant | Run | Exit | Wall (s) | Load 1-min before→after | Arm | Own tests (s) | Selection tests (s) | Reruns (n) | Reruns (s) | Repeats (n, s) | Reruns ÷ own tests (cut short) | Reruns ÷ head B+T | Head B+T (s) | Total (s) | Multiplier |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| KoichiroKAMADA-Yashima-15-free | 1 | 0 | 178.7 | 1.09→1.26 | R01 | 5.67 | 0.00 | 1 | 5.8 | 2, 12.2 | 1.0 | 0.25 | 23.1 | 175.3 | 7.58 |
| KoichiroKAMADA-Yashima-15-free | 1 | 0 | 178.7 | 1.09→1.26 | R11 | 5.97 | 6.08 | 12 | 73.2 | 2, 11.6 | 12.3 | 3.17 | 23.1 | 175.3 | 7.58 |
| KoichiroKAMADA-Yashima-15-late | 1 | 0 | 122.5 | 1.47→1.31 | R01 | 5.64 | 0.00 | 1 | 6.2 | 2, 11.3 | 1.1 | 0.21 | 30.1 | 117.6 | 3.91 |
| KoichiroKAMADA-Yashima-15-late | 1 | 0 | 122.5 | 1.47→1.31 | R11 | 13.18 | 5.88 | 2 | 10.9 | 2, 11.8 | 0.8 | 0.36 | 30.1 | 117.6 | 3.91 |
| KoichiroKAMADA-Yashima-15-mid | 1 | 0 | 137.4 | 1.26→1.42 | R01 | 6.26 | 0.00 | 1 | 5.7 | 2, 12.6 | 0.9 | 0.22 | 25.5 | 131.2 | 5.16 |
| KoichiroKAMADA-Yashima-15-mid | 1 | 0 | 137.4 | 1.26→1.42 | R11 | 6.80 | 5.52 | 4 | 26.5 | 2, 12.2 | 3.9 | 1.04 | 25.5 | 131.2 | 5.16 |
| KoichiroKAMADA-Yashima-15-pass | 1 | 0 | 76.4 | 1.42→1.10 | R01 | 5.38 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 24.7 | 72.5 | 2.93 |
| KoichiroKAMADA-Yashima-15-pass | 1 | 0 | 76.4 | 1.42→1.10 | R11 | 8.18 | 5.87 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 24.7 | 72.5 | 2.93 |
| MxIris-Reverse-Engineering-swift-semantic-string-1-free | 1 | 0 | 65.6 | 26.26→10.47 | R01 | 0.00 | 0.00 | 0 | 0.0 | 0, 0.0 | nan | 0.00 | 24.4 | 61.7 | 2.53 |
| MxIris-Reverse-Engineering-swift-semantic-string-1-free | 1 | 0 | 65.6 | 26.26→10.47 | R11 | 4.83 | 0.00 | 2 | 10.0 | 0, 0.0 | 2.1 | 0.41 | 24.4 | 61.7 | 2.53 |
| MxIris-Reverse-Engineering-swift-semantic-string-1-late | 1 | 0 | 65.7 | 10.47→5.02 | R01 | 0.00 | 0.00 | 0 | 0.0 | 0, 0.0 | nan | 0.00 | 29.3 | 62.4 | 2.13 |
| MxIris-Reverse-Engineering-swift-semantic-string-1-late | 1 | 0 | 65.7 | 10.47→5.02 | R11 | 11.29 | 0.00 | 1 | 4.7 | 0, 0.0 | 0.4 | 0.16 | 29.3 | 62.4 | 2.13 |
| MxIris-Reverse-Engineering-swift-semantic-string-1-pass | 1 | 0 | 60.6 | 62.05→26.26 | R01 | 0.00 | 0.00 | 0 | 0.0 | 0, 0.0 | nan | 0.00 | 23.8 | 55.7 | 2.34 |
| MxIris-Reverse-Engineering-swift-semantic-string-1-pass | 1 | 0 | 60.6 | 62.05→26.26 | R11 | 5.97 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 23.8 | 55.7 | 2.34 |
| Outdooractive-gis-tools-csv-6-free | 1 | 0 | 126.9 | 2.03→1.58 | R01 | 5.95 | 0.00 | 1 | 6.1 | 2, 12.7 | 1.0 | 0.25 | 24.9 | 123.7 | 4.97 |
| Outdooractive-gis-tools-csv-6-free | 1 | 0 | 126.9 | 2.03→1.58 | R11 | 6.74 | 6.00 | 3 | 18.4 | 2, 12.6 | 2.7 | 0.74 | 24.9 | 123.7 | 4.97 |
| Outdooractive-gis-tools-csv-6-late | 1 | 0 | 126.8 | 1.62→1.78 | R01 | 5.89 | 0.00 | 1 | 6.6 | 2, 12.4 | 1.1 | 0.22 | 30.3 | 123.9 | 4.08 |
| Outdooractive-gis-tools-csv-6-late | 1 | 0 | 126.8 | 1.62→1.78 | R11 | 11.84 | 6.05 | 2 | 12.9 | 2, 13.1 | 1.1 | 0.42 | 30.3 | 123.9 | 4.08 |
| Outdooractive-gis-tools-csv-6-pass | 1 | 0 | 86.6 | 1.44→2.03 | R01 | 6.56 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 25.2 | 82.9 | 3.29 |
| Outdooractive-gis-tools-csv-6-pass | 1 | 0 | 86.6 | 1.44→2.03 | R11 | 6.07 | 6.25 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 25.2 | 82.9 | 3.29 |
| Ryu0118-swift-interaction-2-free | 1 | 0 | 153.3 | 2.12→1.28 | R01 | 6.23 | 0.00 | 1 | 6.3 | 2, 13.3 | 1.0 | 0.31 | 20.6 | 147.2 | 7.16 |
| Ryu0118-swift-interaction-2-free | 1 | 0 | 153.3 | 2.12→1.28 | R11 | 7.03 | 6.39 | 8 | 51.9 | 2, 12.3 | 7.4 | 2.52 | 20.6 | 147.2 | 7.16 |
| Ryu0118-swift-interaction-2-late | 1 | 0 | 117.2 | 1.28→0.98 | R01 | 7.07 | 0.00 | 1 | 6.0 | 2, 13.3 | 0.9 | 0.24 | 25.2 | 113.9 | 4.52 |
| Ryu0118-swift-interaction-2-late | 1 | 0 | 117.2 | 1.28→0.98 | R11 | 11.65 | 6.70 | 2 | 13.0 | 2, 12.3 | 1.1 | 0.52 | 25.2 | 113.9 | 4.52 |
| Ryu0118-swift-interaction-2-pass | 1 | 0 | 71.1 | 3.04→2.12 | R01 | 6.61 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 20.8 | 69.2 | 3.33 |
| Ryu0118-swift-interaction-2-pass | 1 | 0 | 71.1 | 3.04→2.12 | R11 | 6.99 | 7.08 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 20.8 | 69.2 | 3.33 |
| dankogai-swift-sion-13-free | 1 | 0 | 147.8 | 1.04→1.31 | R01 | 6.30 | 0.00 | 1 | 6.0 | 2, 12.6 | 1.0 | 0.28 | 21.8 | 146.5 | 6.72 |
| dankogai-swift-sion-13-free | 1 | 0 | 147.8 | 1.04→1.31 | R11 | 5.90 | 6.44 | 8 | 49.1 | 2, 12.6 | 8.3 | 2.25 | 21.8 | 146.5 | 6.72 |
| dankogai-swift-sion-13-late | 1 | 0 | 122.5 | 1.31→3.04 | R01 | 6.84 | 0.00 | 1 | 5.8 | 2, 12.8 | 0.8 | 0.21 | 27.7 | 118.2 | 4.27 |
| dankogai-swift-sion-13-late | 1 | 0 | 122.5 | 1.31→3.04 | R11 | 11.65 | 5.37 | 2 | 12.4 | 2, 13.2 | 1.1 | 0.45 | 27.7 | 118.2 | 4.27 |
| dankogai-swift-sion-13-pass | 1 | 0 | 66.2 | 1.31→1.04 | R01 | 5.95 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 20.3 | 64.4 | 3.18 |
| dankogai-swift-sion-13-pass | 1 | 0 | 66.2 | 1.31→1.04 | R11 | 5.70 | 6.32 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 20.3 | 64.4 | 3.18 |
| drewmccormack-Forked-27-free | 1 | 0 | 254.8 | 2.87→1.28 | R01 | 7.34 | 0.00 | 1 | 7.2 | 2, 13.8 | 1.0 | 0.13 | 56.5 | 250.2 | 4.43 |
| drewmccormack-Forked-27-free | 1 | 0 | 254.8 | 2.87→1.28 | R11 | 15.68 | 6.99 | 10 | 72.4 | 2, 13.9 | 4.6 | 1.28 | 56.5 | 250.2 | 4.43 |
| drewmccormack-Forked-27-late | 1 | 0 | 203.5 | 1.34→1.80 | R01 | 7.53 | 0.00 | 1 | 7.1 | 2, 15.3 | 0.9 | 0.11 | 63.2 | 200.9 | 3.18 |
| drewmccormack-Forked-27-late | 1 | 0 | 203.5 | 1.34→1.80 | R11 | 20.97 | 6.73 | 2 | 14.0 | 2, 13.6 | 0.7 | 0.22 | 63.2 | 200.9 | 3.18 |
| drewmccormack-Forked-27-pass | 1 | 0 | 152.5 | 1.16→2.77 | R01 | 7.44 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 56.8 | 150.7 | 2.65 |
| drewmccormack-Forked-27-pass | 1 | 0 | 152.5 | 1.16→2.77 | R11 | 15.45 | 6.74 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 56.8 | 150.7 | 2.65 |
| gaelic-ghost-MaxVol-4-free | 1 | 0 | 183.2 | 2.41→1.87 | R01 | 6.64 | 0.00 | 1 | 7.6 | 2, 14.4 | 1.1 | 0.22 | 34.6 | 179.2 | 5.17 |
| gaelic-ghost-MaxVol-4-free | 1 | 0 | 183.2 | 2.41→1.87 | R11 | 7.78 | 7.06 | 7 | 49.8 | 2, 12.8 | 6.4 | 1.44 | 34.6 | 179.2 | 5.17 |
| gaelic-ghost-MaxVol-4-late | 1 | 0 | 152.5 | 1.87→2.15 | R01 | 7.71 | 0.00 | 1 | 6.7 | 2, 13.7 | 0.9 | 0.16 | 41.7 | 151.2 | 3.62 |
| gaelic-ghost-MaxVol-4-late | 1 | 0 | 152.5 | 1.87→2.15 | R11 | 12.88 | 6.74 | 2 | 14.0 | 2, 13.8 | 1.1 | 0.34 | 41.7 | 151.2 | 3.62 |
| gaelic-ghost-MaxVol-4-pass | 1 | 0 | 101.4 | 0.98→2.36 | R01 | 6.83 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 33.3 | 97.6 | 2.93 |
| gaelic-ghost-MaxVol-4-pass | 1 | 0 | 101.4 | 0.98→2.36 | R11 | 7.13 | 6.75 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 33.3 | 97.6 | 2.93 |
| openflocon-FloconSwift-30-free | 1 | 0 | 137.2 | 2.25→1.39 | R01 | 6.14 | 0.00 | 1 | 5.5 | 2, 12.0 | 0.9 | 0.23 | 24.2 | 133.7 | 5.51 |
| openflocon-FloconSwift-30-free | 1 | 0 | 137.2 | 2.25→1.39 | R11 | 6.17 | 5.69 | 5 | 31.7 | 2, 11.1 | 5.1 | 1.31 | 24.2 | 133.7 | 5.51 |
| openflocon-FloconSwift-30-late | 1 | 0 | 121.9 | 1.39→1.42 | R01 | 6.24 | 0.00 | 1 | 5.7 | 2, 11.6 | 0.9 | 0.19 | 29.2 | 116.2 | 3.98 |
| openflocon-FloconSwift-30-late | 1 | 0 | 121.9 | 1.39→1.42 | R11 | 11.40 | 5.58 | 2 | 11.0 | 2, 11.3 | 1.0 | 0.38 | 29.2 | 116.2 | 3.98 |
| openflocon-FloconSwift-30-pass | 1 | 0 | 76.3 | 2.62→2.18 | R01 | 6.00 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 24.4 | 73.7 | 3.02 |
| openflocon-FloconSwift-30-pass | 1 | 0 | 76.3 | 2.62→2.18 | R11 | 6.37 | 6.20 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 24.4 | 73.7 | 3.02 |
| rryam-MusadoraKit-107-free | 1 | 0 | 147.3 | 2.69→1.50 | R01 | 6.56 | 0.00 | 1 | 6.6 | 2, 12.2 | 1.0 | 0.23 | 29.0 | 141.9 | 4.9 |
| rryam-MusadoraKit-107-free | 1 | 0 | 147.3 | 2.69→1.50 | R11 | 7.61 | 6.37 | 4 | 26.5 | 2, 12.4 | 3.5 | 0.92 | 29.0 | 141.9 | 4.9 |
| rryam-MusadoraKit-107-late | 1 | 0 | 142.9 | 1.68→1.44 | R01 | 6.49 | 0.00 | 1 | 6.9 | 2, 13.1 | 1.1 | 0.19 | 35.6 | 136.6 | 3.84 |
| rryam-MusadoraKit-107-late | 1 | 0 | 142.9 | 1.68→1.44 | R11 | 13.95 | 6.62 | 2 | 12.4 | 2, 12.7 | 0.9 | 0.35 | 35.6 | 136.6 | 3.84 |
| rryam-MusadoraKit-107-mid | 1 | 0 | 147.7 | 1.50→1.57 | R01 | 6.62 | 0.00 | 1 | 6.7 | 2, 12.8 | 1.0 | 0.23 | 29.6 | 144.6 | 4.89 |
| rryam-MusadoraKit-107-mid | 1 | 0 | 147.7 | 1.50→1.57 | R11 | 7.33 | 6.27 | 4 | 26.2 | 2, 14.1 | 3.6 | 0.89 | 29.6 | 144.6 | 4.89 |
| rryam-MusadoraKit-107-pass | 1 | 0 | 90.9 | 5.02→2.66 | R01 | 6.84 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 31.7 | 85.4 | 2.69 |
| rryam-MusadoraKit-107-pass | 1 | 0 | 90.9 | 5.02→2.66 | R11 | 6.93 | 6.27 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 31.7 | 85.4 | 2.69 |
| searlsco-splint-55-free | 1 | 0 | 132.3 | 1.93→1.22 | R01 | 5.77 | 0.00 | 1 | 6.4 | 2, 11.3 | 1.1 | 0.33 | 19.3 | 126.5 | 6.57 |
| searlsco-splint-55-free | 1 | 0 | 132.3 | 1.93→1.22 | R11 | 6.14 | 6.35 | 6 | 35.4 | 2, 11.7 | 5.8 | 1.84 | 19.3 | 126.5 | 6.57 |
| searlsco-splint-55-late | 1 | 0 | 117.2 | 1.28→1.16 | R01 | 6.05 | 0.00 | 1 | 6.0 | 2, 12.3 | 1.0 | 0.23 | 25.7 | 111.7 | 4.34 |
| searlsco-splint-55-late | 1 | 0 | 117.2 | 1.28→1.16 | R11 | 12.08 | 5.41 | 2 | 13.1 | 2, 12.6 | 1.1 | 0.51 | 25.7 | 111.7 | 4.34 |
| searlsco-splint-55-pass | 1 | 0 | 65.9 | 1.78→1.93 | R01 | 5.49 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 19.4 | 60.6 | 3.12 |
| searlsco-splint-55-pass | 1 | 0 | 65.9 | 1.78→1.93 | R11 | 6.40 | 5.49 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 19.4 | 60.6 | 3.12 |
| wickwirew-PureSQL-13-free | 1 | 0 | 254.4 | 3.76→1.75 | R01 | 5.96 | 0.00 | 1 | 6.7 | 2, 13.1 | 1.1 | 0.10 | 64.5 | 249.4 | 3.87 |
| wickwirew-PureSQL-13-free | 1 | 0 | 254.4 | 3.76→1.75 | R11 | 15.93 | 6.36 | 9 | 58.7 | 2, 13.1 | 3.7 | 0.91 | 64.5 | 249.4 | 3.87 |
| wickwirew-PureSQL-13-late | 1 | 0 | 218.9 | 1.75→2.62 | R01 | 6.77 | 0.00 | 1 | 6.1 | 2, 13.0 | 0.9 | 0.08 | 73.8 | 212.9 | 2.88 |
| wickwirew-PureSQL-13-late | 1 | 0 | 218.9 | 1.75→2.62 | R11 | 21.22 | 6.32 | 2 | 13.2 | 2, 13.0 | 0.6 | 0.18 | 73.8 | 212.9 | 2.88 |
| wickwirew-PureSQL-13-pass | 1 | 0 | 172.7 | 1.82→3.76 | R01 | 6.22 | 0.00 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 69.1 | 170.8 | 2.47 |
| wickwirew-PureSQL-13-pass | 1 | 0 | 172.7 | 1.82→3.76 | R11 | 15.85 | 6.52 | 0 | 0.0 | 0, 0.0 | 0.0 | 0.00 | 69.1 | 170.8 | 2.47 |

### Cells

| Variant | Run | Planted test R00 / R01 / R10 / R11 | Primary | Other rows R11 | Other rows R01 | CR1 | Warnings |
|---|---|---|---|---|---|---|---|
| KoichiroKAMADA-Yashima-15-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 99 | NOT-MEANINGFUL 99 | none | none |
| KoichiroKAMADA-Yashima-15-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 99 | NOT-MEANINGFUL 99 | none | none |
| KoichiroKAMADA-Yashima-15-mid | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 99 | NOT-MEANINGFUL 99 | none | none |
| KoichiroKAMADA-Yashima-15-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 99 | NOT-MEANINGFUL 99 | none | none |
| MxIris-Reverse-Engineering-swift-semantic-string-1-free | 1 | ABSENT / HARNESS-INCOMPATIBLE / ABSENT / CRASH | N4 | FAIL 1, PASS 384 | NOT-MEANINGFUL 385 | none | none |
| MxIris-Reverse-Engineering-swift-semantic-string-1-late | 1 | ABSENT / HARNESS-INCOMPATIBLE / ABSENT / CRASH | N4 | FAIL 1, PASS 384 | NOT-MEANINGFUL 385 | none | none |
| MxIris-Reverse-Engineering-swift-semantic-string-1-pass | 1 | ABSENT / HARNESS-INCOMPATIBLE / ABSENT / PASS | H1 | FAIL 1, PASS 384 | NOT-MEANINGFUL 385 | none | none |
| Outdooractive-gis-tools-csv-6-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 181 | NOT-MEANINGFUL 181 | none | none |
| Outdooractive-gis-tools-csv-6-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 181 | NOT-MEANINGFUL 181 | none | none |
| Outdooractive-gis-tools-csv-6-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 181 | NOT-MEANINGFUL 181 | none | none |
| Ryu0118-swift-interaction-2-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 38 | NOT-MEANINGFUL 38 | none | none |
| Ryu0118-swift-interaction-2-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 38 | NOT-MEANINGFUL 38 | none | none |
| Ryu0118-swift-interaction-2-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 38 | NOT-MEANINGFUL 38 | none | none |
| dankogai-swift-sion-13-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 62 | NOT-MEANINGFUL 62 | none | none |
| dankogai-swift-sion-13-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 62 | NOT-MEANINGFUL 62 | none | none |
| dankogai-swift-sion-13-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 62 | NOT-MEANINGFUL 62 | none | none |
| drewmccormack-Forked-27-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 165 | NOT-MEANINGFUL 165 | none | none |
| drewmccormack-Forked-27-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 165 | NOT-MEANINGFUL 165 | none | none |
| drewmccormack-Forked-27-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 165 | NOT-MEANINGFUL 165 | none | none |
| gaelic-ghost-MaxVol-4-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 37 | NOT-MEANINGFUL 37 | none | none |
| gaelic-ghost-MaxVol-4-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 37 | NOT-MEANINGFUL 37 | none | none |
| gaelic-ghost-MaxVol-4-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 37 | NOT-MEANINGFUL 37 | none | none |
| openflocon-FloconSwift-30-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 114 | NOT-MEANINGFUL 114 | none | none |
| openflocon-FloconSwift-30-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 114 | NOT-MEANINGFUL 114 | none | none |
| openflocon-FloconSwift-30-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 114 | NOT-MEANINGFUL 114 | none | none |
| rryam-MusadoraKit-107-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 191 | NOT-MEANINGFUL 191 | none | none |
| rryam-MusadoraKit-107-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 191 | NOT-MEANINGFUL 191 | none | none |
| rryam-MusadoraKit-107-mid | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 191 | NOT-MEANINGFUL 191 | none | none |
| rryam-MusadoraKit-107-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 191 | NOT-MEANINGFUL 191 | none | none |
| searlsco-splint-55-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 178 | NOT-MEANINGFUL 178 | none | none |
| searlsco-splint-55-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 178 | NOT-MEANINGFUL 178 | none | none |
| searlsco-splint-55-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 178 | NOT-MEANINGFUL 178 | none | none |
| wickwirew-PureSQL-13-free | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 258 | NOT-MEANINGFUL 258 | none | none |
| wickwirew-PureSQL-13-late | 1 | ABSENT / CRASH / ABSENT / CRASH | N4 | PASS 258 | NOT-MEANINGFUL 258 | none | none |
| wickwirew-PureSQL-13-pass | 1 | ABSENT / PASS / ABSENT / PASS | N3 | PASS 258 | NOT-MEANINGFUL 258 | none | none |
