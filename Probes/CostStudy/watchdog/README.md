# SW-20's watchdog on a real package: apple/swift-homomorphic-encryption #291

The NFR-15 study (`../nfr15/`) left #291 bounded: its reference test hit the 1-hour cap, and its Tier 2 run
took 6,202 s with 57 and 62 EX-9 reruns per pure arm, read then as passing tests stopped by the default
120 s watchdog (inferred; the report was not kept). This probe keeps the report and measures the tests.
Results: `docs/m0-measurements.md` ("SW-20's watchdog on a real package"), the generated
`../results/watchdog-291.md` (rounds 1 and 2), `../results/watchdog-291-e110.md` and `../results/watchdog-291-e111.md`
(the reruns).

## Files

| File | Runs where | What it does |
|---|---|---|
| `vm.sh <stage-dir>` | host | Starts the Tart VM `revid-corpus` with `<stage-dir>/in` (read-only) and `<stage-dir>/out` shared, runs `guest.sh` (or `GUEST=guest2.sh`, `GUEST=guest3.sh`) there and stops the VM; `REV` names the revid commit, `GUEST_ARGS` are passed on (`revid-only` makes `guest.sh` skip the plain run). `in` holds the guest script and `revid.bundle` (`git bundle create in/revid.bundle HEAD`, or any ref holding `REV`). |
| `guest.sh` | VM only | Round 1: a plain debug `swift test` of #291's head, Swift Testing only, capped at 2 h, with 30 s CPU samples (`cpu.tsv`); then `revid pr --tier 2` as the study ran it (`docs/corpus/revid.yml`, the 2026-03-06 cutoff), keeping `report-default.json`. |
| `guest2.sh` | VM only | Round 2: the six tests round 1 read TIMEOUT, in debug, one `swift test` invocation (a helper per target, in turn), no watchdog, capped at 3 h (`slow-events.jsonl`, `cpu-slow.tsv`); then a release build and run, upstream CI's `swift test -c release`. |
| `guest3.sh` | VM only | Round 3: the 18 tests the E110 rerun left UNATTRIBUTED in R00, in debug with no watchdog, together in one `swift test`, then each alone (`rest-together-*`, `rest-alone-<n>-*`, `rest-alone.txt`, `timings3.tsv`). |
| `analyse.py RESULTS [WATCHDOG]` | host | Markdown from the rounds' out directory: test durations and event-stream silences, CPU samples, the report's cells by arm, its TIMEOUT cells against the plain durations, round 3's together and alone durations. |
| `stream-grow.sh [work-dir]` and `StreamGrow/` | host (own code) | What revid's watchdog can see of a Swift Testing run under `--build-system swiftbuild`, second by second. |

The VM scripts build and run third-party code, so they run only in the VM (`docs/corpus/vm-build.sh`'s
rule). The guest's `/bin/bash` is 3.2.

## Runs (2026-12-09/10, Swift 6.4, Xcode 27, the VM at 6 CPUs and 10 GB)

- Round 1, at cb34850: build 63 s; the plain run capped at 7,200 s; `revid pr` 6,106 s, exit 0.
- Round 2: debug build 70 s; the six tests 9,441 s, exit 0; the release build failed (exit 1, in
  `PrivateInformationRetrievalTests` under `-O -whole-module-optimization`; its log went with the work
  directory), and in the release test step that followed (1.4 s) seven of the eight test targets' helpers could not
  open their bundles and exited on signal 5; `HomomorphicEncryptionExtrasTests` ran its one test, which
  passed. No release figure.
- Round 1's `plain-events.jsonl` was never created, and its console stayed empty: `stream-grow.sh` shows why.
  Under swiftbuild SwiftPM writes the `--event-stream-output-path` file and the console only when `swift
  test` exits; during the run each test target's events go to
  `$TMPDIR/swiftpm-test-output-.XXXXXX/event-stream-N-<target>.jsonl`, one helper per target, one target
  after another. Round 2 wrote its streams inside the guest and copied them out.
- The E110 rerun: `guest.sh revid-only` with revid built from E110's working tree (a temporary commit, 321a440, bundled
  for the guest): `revid pr` 6,722 s, exit 0 (`../results/watchdog-291-e110.md`, made from the rerun's report, round 2's
  and round 3's files).
- Round 3: debug build 88 s; the 18 tests together 200 s, each alone 2–44 s, all exit 0.
- The E111 rerun: `guest.sh revid-only` with revid built from E111's working tree before its module-only rule (a
  temporary commit, 34272a0): `revid pr` 5,331 s, exit 0 (`../results/watchdog-291-e111.md`, made from the rerun's
  report and round 2's files).

## Results in short

- The six TIMEOUT tests pass in debug, taking 218–8,081 s each, and record no event while they run (none is
  parameterised). `matrixMulLargeDimensions()` alone takes 2.24 h. The test helper used one core per running test
  throughout (100 % and 3 threads, 200 % and 4 with two running).
- Round 1's revid report (cb34850): R00 and R11 each have 6 TIMEOUT cells (those six tests, stopped while running alone), 32
  and 34 UNATTRIBUTED cells, and the rest PASS; R01 and R10 are NOT-MEANINGFUL (no row meaningful there).
- `stream-grow.sh` on the host: the channel file absent and the console at 0 bytes until the exit at 26 s,
  while the per-target streams grew at 3, 10, 11 and 18 s and the helper changed at 2 and 10 s. So during a Swift Testing run revid's watchdog sees
  only a helper start or exit (E16's third activity source).
- With E110 (the rerun): UNATTRIBUTED 32/34 → 18/13, tests run alone 60/53 → 32/35, first runs 133 → 411/512 s,
  `revid pr` 6,106 → 6,722 s; `keywordPirMulPirLargeParameters()` and `extractDenseRow()` read FLAKY(2/3) in R11.
- Round 3: the 18 tests left UNATTRIBUTED are quick (0.6–43 s alone; together 199 s, no event gap over 24 s). Likely
  cause (reproduced on a host probe package, inferred on #291): tests of helpers SwiftPM starts after the watchdog
  fired, killed at its next session scan but read as running (`docs/m0-measurements.md`).
- With E111 (the second rerun): UNATTRIBUTED 18/13 → 0/0, tests run alone 32/35 → 6/5, Indeterminate rows 20 → 1,
  `revid pr` 6,722 → 5,331 s; the six slow tests still read TIMEOUT in R00; in R11 five do and `extractDenseRow()`
  reads FLAKY(2/3).
