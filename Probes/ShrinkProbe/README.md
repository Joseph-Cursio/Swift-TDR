# ShrinkProbe: does a failing property shrink past the watchdog? (SW-20)

SW-20's **[U]**: swift-property-based shrinks a failing property in an uncapped greedy loop that
re-runs the test body for every candidate, so a red randomised arm may read `TIMEOUT` under revid's
120 s watchdog where a green one would not. This probe measures how long that loop takes, by input
shape, and `revid-run.sh` runs two such properties through `revid pr`.

```bash
./run.sh                 # fast shapes 10 runs each, then slow shapes 5 runs each (~30 min)
SHRINK_PROBE_TESTS="structArraySlow" SHRINK_PROBE_RUNS=10 ./run.sh   # a subset
./revid-run.sh run1      # the two-commit package through revid pr (5 to 8 min)
./revid-run.sh w60 --watchdog 60 --keep-workspaces   # extra revid pr arguments pass through
```

`run.sh` copies the package to `$SHRINK_PROBE_WORK` (default `$TMPDIR/revid-shrink-probe`), builds
it the way revid does (debug, `--build-system swiftbuild`) and runs each test **alone and serially**
with `--disable-xctest` and the 6.4 event stream (`measure.py`). A run still going after
`SHRINK_PROBE_CAP` seconds (default 600) is killed and marked capped; none was. It writes
`Captures/swift-<version>/runs.tsv` (one row per run) and `summary.txt` (per test: n, median, p90 by
nearest rank, range). Raw consoles and streams stay in the work directory. Every test fails by
design. Fetching swift-property-based needs the network; it is pinned to 2.0.1 (`Package.resolved`,
the same pin as the planted `pbt-*` fixtures).

This package is not part of the root package and is not linted.

## What the library does (2.0.1, read from its source)

- Shrinking is **on by default** on Swift 6.2 and later: the package's default trait
  `EnableShrinking`. No test here sets `.shrinking`.
- `propertyCheck` stops at the first failing trial, then loops: take the current input's candidates
  in order, run the body on each until one still fails, accept it, start again; stop when a full pass
  finds none. No cap on steps, candidates or time. The only exit is `Task.isCancelled`, which returns
  **without recording the property's issue** (a `.timeLimit` would cut it short that way).
- Candidates: an integer yields its bound first, then midpoints back towards itself (about log2 of
  the distance); a collection yields each single-element removal, then each element's own
  candidates; `zip` composes per field; characters (`Gen.letter`, `letterOrNumber`) do not shrink, so
  strings shrink only by removal.
- Shrink runs are wrapped in `IssueHandlingTrait.compactMapIssues` and their issues dropped, so the
  **event stream is silent for the whole shrink**: one test's records are `testStarted`, then, after
  the shrink, two `issueRecorded` (the final run's failure and the property's summary) and
  `testEnded`. revid's watchdog (E16) counts growth of the stream as activity, so the shrink is
  inactivity unless another test in the same process emits events.
- The library's message reports accepted steps ("shrunk down from … after N iterations"), not the
  candidates tried. `ShrinkMeter` counts body calls; candidates = calls after the first failure,
  less the final recording run. Its accepted-step count matched the message in every run.

## Shapes

Every property fails on most first trials. `*Slow` adds `Task.sleep(for: .milliseconds(10))` to the
body (an I/O-bound test); that 10 ms sleep cost 14.0 ms per call in practice.

| Test | Input | Property |
|---|---|---|
| `intWide` | `Gen.int()` | `< 1_000` |
| `intRare` | `Gen.int(in: 0...10_000)` | `< 9_900` (about 1% of draws) |
| `stringLength` | `letterOrNumber.string(of: 0...200)` | `count < 50` |
| `intArraySum` | `int(in: 0...1_000).array(of: 0...100)` | sum `< 10_000` |
| `structArray` | up to 50 `Item`s (zip of a 1–8 letter name, quantity 1...20, price 0...10_000) | total value `< 1_000_000` |
| `structArrayLarge` | the same, up to 200 items | `< 4_000_000` |
| `nestedArrays` | `int(in: 0...100).array(of: 0...20).array(of: 0...20)` | sum `< 5_000` |

## Results (Swift 6.4, macOS 27.3, Apple M1, 8 cores; 2 December 2026)

The committed captures come from these three invocations (the defaults of `./run.sh` would give
n=10 and 5 instead; `measure.py` replaces a named test's earlier rows):

```bash
SHRINK_PROBE_WORK=<scratch>/work SHRINK_PROBE_RUNS=20 \
  SHRINK_PROBE_TESTS="intWide intRare stringLength intArraySum structArray structArrayLarge nestedArrays" ./run.sh
SHRINK_PROBE_WORK=<scratch>/work SHRINK_PROBE_RUNS=5 \
  SHRINK_PROBE_TESTS="intWideSlow stringLengthSlow intArraySumSlow nestedArraysSlow" ./run.sh
SHRINK_PROBE_WORK=<scratch>/work SHRINK_PROBE_RUNS=10 SHRINK_PROBE_TESTS=structArraySlow ./run.sh
```

Shared machine with background load: one-minute load average 1.7–3.6 during the runs (in
`runs.tsv`). Runs were serial; nothing else of this probe ran alongside. p90 is nearest rank, which
for n=5 is the maximum. 170 runs in all.

**Candidates tried while shrinking** (body calls after the first failure; fast and slow runs
pooled, since the count does not depend on the body's cost), and the total cost per candidate (body
plus the library's own 0.02–0.11 ms) at which a shrink of that size reaches 120 s:

| Shape | n | Median | p90 | Max | 120 s ÷ median | 120 s ÷ p90 |
|---|---|---|---|---|---|---|
| `intRare` (17 of 20 runs failed) | 17 | 56 | 72 | 83 | 2.1 s | 1.7 s |
| `stringLength` | 25 | 115 | 174 | 184 | 1.0 s | 0.69 s |
| `intWide` | 25 | 149 | 165 | 169 | 0.81 s | 0.73 s |
| `intArraySum` | 25 | 319 | 392 | 438 | 0.38 s | 0.31 s |
| `nestedArrays` | 25 | 1,091 | 1,443 | 1,728 | 110 ms | 83 ms |
| `structArray` | 30 | 6,696 | 16,045 | 20,776 | 18 ms | 7.5 ms |
| `structArrayLarge` (fast only) | 20 | 170,473 | 194,828 | 243,174 | 0.70 ms | 0.62 ms |

For `structArrayLarge` the library's own 0.11 ms per candidate is a sixth of that: the body's share is
0.59 ms at the median and 0.50 ms at p90, so a ≤ 200-struct input passes 120 s in about half the runs
at a body of about 0.6 ms. For the other shapes the library's cost is under 1 % of the figure.

**Time to the first failure** is not where the time goes: the first failing trial was trial 1–7
(median 1–3) for every shape but `intRare` (median 46, p90 85), at most 0.06 s in.

**Whole test time including the shrink** (the meter's start to end; `summary.txt` has the rest):

| Test | n | Median (s) | p90 (s) | Range (s) | Over 120 s |
|---|---|---|---|---|---|
| `intWide`, `intRare`, `stringLength`, `intArraySum`, `nestedArrays` (fast) | 20 each (`intRare`: the 17 that failed) | ≤ 0.044 | ≤ 0.055 | — | 0 |
| `structArray` (fast) | 20 | 0.24 | 0.63 | 0.08–0.95 | 0 |
| `structArrayLarge` (fast) | 20 | 18.8 | 24.2 | 11.6–32.8 | 0 |
| `stringLengthSlow` | 5 | 1.2 | 2.3 | 0.9–2.3 | 0 |
| `intWideSlow` | 5 | 2.3 | 2.4 | 1.9–2.4 | 0 |
| `intArraySumSlow` | 5 | 4.6 | 6.0 | 4.1–6.0 | 0 |
| `nestedArraysSlow` | 5 | 11.3 | 20.8 | 9.5–20.8 | 0 |
| `structArraySlow` | 10 | 78.1 | 136.7 | 25.2–266.7 | 2 (136.7, 266.7) |

- Shrink time is body cost × candidates: over the 30 slow runs, test time = −0.72 s + 14.03 ms ×
  calls (largest residual 9.2 s). The fixed per-candidate overhead is the library's: 0.02–0.08 ms
  for the small shapes, 0.11 ms for `structArrayLarge`, whose candidates copy arrays of up to 200
  structs.
- The shrink emits nothing: the first failing trial came at most 0.06 s into the test
  (`first_failure_s`), yet no `issueRecorded` instant appears before the test's end, so the first
  failing trial's issue and every shrink run's are dropped. (The longest gap between event instants
  equalled the test time in all 170 runs, but that holds for any run of a single test, the 3 `intRare`
  runs with no failure included. The probe measures gaps between event instants, a stand-in for E16's
  watchdog, which watches the stream and log files grow.)
- `structArray`'s candidate count is heavy-tailed (pooled: median 6,696, max 20,776). At the body
  costs below, the share of its 30 observed counts whose shrink would pass 120 s: 0/30 at 5 ms, 7/30
  at 10 ms, 9/30 at 14.2 ms (the measured slow body; 2/10 observed directly), 18/30 at 20 ms, 29/30
  at 50 ms.

## Through revid (`revid-run.sh`)

`RevidRun/base` is a package whose `Basket.parcels` never splits; `RevidRun/head` fixes it and adds
`parcelsOfItemsFitTheLimit()` (the `structArraySlow` shape) and `parcelsOfCartsFitTheLimit()` (the
`nestedArraysSlow` shape). Both pass on head code (R11) and fail, then shrink, on base code (R01).
The base already depends on swift-property-based, so SW-9 does not gate R01. Three runs of the
release build of revid at `30354c6` (no file under `Sources/`, `Package.swift` or `Package.resolved`
was newer than the binary), serial; `revid-<label>.txt` has each run's rows, cells and timing.
`revid-run.sh` now also records the revid commit in each `.meta`; the committed captures predate
that. Shrink durations come from the kept workspaces' event streams (runs 2 and 3 only).

| Run | Watchdog | Items row: R01 cell, primary | Carts row | R01 shrinks of the items test (s) | R01 arm (s) | Wall (s) |
|---|---|---|---|---|---|---|
| run1 | 120 | UNATTRIBUTED, gate (Indeterminate) | FAIL, N1 | not kept; see below | 399.2 | 458 |
| run2-kept | 120 | FAIL, N1 (expected) | FAIL, N1 | 74.5 (in-process), 70.0, 55.0 (EX-5 repeats) | 233.0 | 293 |
| run3-watchdog60-kept | 60 | TIMEOUT, N1i (note) | FAIL, N1 | stopped 4 times: in-process at 74.0 s, alone, and both repeats at about 60 s | 302.5 | 365 |

- **run1** (inferred from its timing and `CrashAttribution.isolate`; its workspaces were not kept):
  the in-process run was stopped (133.6 s: 120 s after the carts test's last event at about 12 s).
  The alone rerun then *finished*, so E17 discarded its outcome and ran the test again "together";
  that third shrink was stopped too, and a together run with no result reads UNATTRIBUTED, not
  TIMEOUT. Two reruns took 231.3 s, so the alone run took about 110 s. No warning was printed.
- **run3**: a TIMEOUT on R01 turns the new test's N1 "Demonstrates change" into N1i "Fails on old
  code for an incidental reason" (note).
- EX-5 repeated both red randomised cells in fresh processes, two repeats each, and each repeat
  shrinks again: R01 spent 151.5 s on 4 repeats in run2, of which the items shrinks were 125.0 s
  (70.0 + 55.0) and the carts repeats about 19.3 s (9.7 + 9.6); and 160.7 s in run3, of which the
  carts repeats were about 32 s (11.2 + 20.4) and the rest the items test's stopped repeats.
- Head build + test was 14.1–15.1 s, and revid's multiplier read 20.6–30.1×. These multipliers are
  illustrative for this synthetic package (a deliberately slowed shrink against a 15 s build), not
  NFR-15 or SM-8 evidence.

### At 04a656e (after E101, E110, E111)

The same package rerun three times, serially, with the release build of `04a656e` and the default
120 s watchdog (`./revid-run.sh at04a656e-run<N> --keep-workspaces`, 2026-12-10 17:37–18:02 local, load
1.8–3.2; captures `revid-at04a656e-run{1,2,3}.txt`). R01's "tests" is its in-process full run, where
both properties shrink side by side; a stopped test reruns alone (EX-9).

| Run | Items row: R01 cell, primary | Carts row | R01 in-process run (s) | R01 alone reruns (n, s) | R01 repeats (n, s) | Wall (s) |
|---|---|---|---|---|---|---|
| at04a656e-run1 | FAIL, N1 | FAIL, N1 | 97.8 | 0 | 4, 289.3 | 478 |
| at04a656e-run2 | FAIL, N1 | FAIL, N1 | 125.1 | 0 | 4, 236.3 | 452 |
| at04a656e-run3 | TIMEOUT, N1i (note) | FAIL, N1 | 142.2 | 1, 125.0 | 4, 213.3 | 571 |

- **run3 reads TIMEOUT at the default watchdog:** the in-process run was stopped, the items test reran
  alone, and its shrink passed 120 s with no event (the rerun took 125.0 s), so the cell is TIMEOUT
  and the new test's primary N1i "Fails on old code for an incidental reason", SW-20's false reading,
  which the 30354c6 runs showed only at a 60 s watchdog.
- **No run read UNATTRIBUTED** (run1 at 30354c6 did, through E17's discarded alone outcome); none of
  these three had an alone rerun that finished, the case that led there. run2's in-process run lasted 125.1 s and still
  read FAIL: the watchdog fires after 120 s without activity, and the carts test's events and the
  live stream (E110) counted.
- EX-5's four repeats re-shrink every time: 213.3–289.3 s per run, more than the in-process run.

## Turning shrinking off

`--disable-default-traits` applies to the root package only: tried once as `swift build
--disable-default-traits` on this package, it failed with "Disabled default traits by command-line
trait configuration on package … that declares no traits". No log of that try was kept, so the
quoted message is unverified. Shrinking can be turned off only in source: `.shrinking(false)` on the test or
suite, or `traits: []` on the dependency in the manifest.

## What this does not answer

Every shape here is synthetic. None of the ten M0 real-repository packages contains a property test
(`git grep` for `PropertyBased`, `propertyCheck`, `SwiftCheck` and `swift-property` at each clone's
HEAD: 0 files), so how often SW-20 happens at real body costs and shapes is still open until the
VA-9 corpus supplies property tests. The risk also needs the base to depend on the library already:
otherwise SW-9 makes R01 HARNESS-INCOMPATIBLE (§12.10), which is why `RevidRun/base` depends on swift-property-based.
