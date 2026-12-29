# NFR-15: tier 2 against a cold head build + test

NFR-15 bounded the PR-level Tier 2 wall-clock at 3× a cold head `build + test` when this ran (since 2026-12-29: median 4×, p90 6×), for PRs touching ≤ 20 tests,
and asks for an M0 study on ≥ 10 repositories with a median and p90. This probe takes its sample from a
corpus draw and runs every build in the Tart VM that builds the corpus, because building a drawn PR runs
third-party code.

```bash
python3 -I Probes/CostStudy/nfr15/select.py tuning-1 > Probes/CostStudy/nfr15/sample-tuning-1.tsv   # counts on stderr
Probes/CostStudy/nfr15/vm-run.sh Probes/CostStudy/nfr15/sample-tuning-1.tsv <clones> <scratch>/results   # ~4 h; VM only
python3 -I Probes/CostStudy/nfr15/summarize.py Probes/CostStudy/nfr15/sample-tuning-1.tsv <scratch>/results > Probes/CostStudy/results/nfr15.md
```

`sample-tuning-1.tsv` is the committed sample (select.py reproduces it byte for byte), and
`Probes/CostStudy/results/nfr15.md` the table from the run of 2026-12-09 at 34cc4cd. That run's raw results
(timings, per-PR summaries, logs) stayed outside the repository. The write-up is in `docs/m0-measurements.md`,
section "NFR-15: tier 2 against a cold head build + test".

## The rerun of 2026-12-15 (fdb89ac, two rounds)

The current figures are the rerun's. `rounds/1/` and `rounds/2/` each hold one vm-run.sh results directory
(`timings.tsv`, `meta.txt`, `<n>.json`) and the `sample.tsv` it ran. Round 1's sample is the committed one without
apple/swift-homomorphic-encryption#291; round 2's is the same with the order column swapped:

```bash
grep -v '^apple/swift-homomorphic-encryption#291' Probes/CostStudy/nfr15/sample-tuning-1.tsv > <scratch>/round-1.tsv
awk -F'\t' -v OFS='\t' '{ $6 = ($6 == "ref-first") ? "revid-first" : "ref-first" } 1' <scratch>/round-1.tsv > <scratch>/round-2.tsv
Probes/CostStudy/nfr15/vm-run.sh <scratch>/round-1.tsv <clones> <scratch>/r1   # ~65 min; round 2 the same way
# rounds/<n>/ is <scratch>/r<n> with round-<n>.tsv added as sample.tsv
for n in 1 2; do
  python3 -I Probes/CostStudy/nfr15/summarize.py Probes/CostStudy/nfr15/rounds/$n/sample.tsv Probes/CostStudy/nfr15/rounds/$n > Probes/CostStudy/results/nfr15-round-$n.md
done
python3 -I Probes/CostStudy/nfr15/compare.py > Probes/CostStudy/results/nfr15-rounds.md
```

## Files

- `select.py` picks the sample: one PR per repository, by SHA-256 rank. A PR is eligible when it:
  - is buildable per §16 M0;
  - has a test target;
  - touches at most 20 tests;
  - has a head that was not resolved under EX-10's cutoff, so the reference builds the pins R11 builds.

  It also alternates which measurement runs first, from one PR to the next.
- `vm-run.sh` (host) works as `docs/corpus/vm-build.sh` does:
  - It bundles HEAD into the VM, with the sample and the clones read-only.
  - It builds `revid` in release mode there and runs `guest.sh`.
  - It copies back only `timings.tsv`, `meta.txt` and one summary JSON per PR, each checked first.
- `guest.sh` (VM) does this for each PR:
  1. a throwaway `swift package resolve` of the head, so SwiftPM's caches are warm for both measurements;
  2. a wait until the 1-minute load is below 3, for at most 180 s, before each of the two measurements
     (the reference's test step follows its build directly);
  3. the cold reference: the head exported with `git archive` into a fresh directory, then
     `swift build --build-tests` and `swift test --skip-build`, both with revid's `--build-system swiftbuild`;
  4. `revid pr --tier 2`, run exactly as `corpus build` runs it but at tier 2, timed from outside as a
     whole process.

  Each step is timed on Perl's `CLOCK_MONOTONIC`. The guest's Python 3.9 gives a per-process monotonic
  clock, so it is not used. Each step is capped (1 h per reference step, 3 h per revid run). The cap
  sends SIGTERM, then SIGKILL 30 s later, to the step's descendants still linked to it by parent, which
  includes SwiftPM's test helper and xctest. A process-group signal would miss them, because SwiftPM
  gives each test process its own process group (E16). A descendant orphaned before the cap is not
  reached. A capped step's time ends when its leader exits, so the SIGKILL grace is not timed. The
  run of 2026-12-09 used an earlier cap that signalled only the step's process group; its one capped
  step is noted in the write-up.
- The per-PR summary keeps each report's timing block, the arms' statuses and the row classes, never
  the report itself. `meta.txt` records revid's commit and binary hash, and the SHA-256 of the guest
  script and the sample (added after the run of 2026-12-09).
- `summarize.py` turns the results into a table:
  - each PR's ratio (revid ÷ reference build + test);
  - E94's multiplier from the report, whose reference is R11's own resolution + build + tests;
  - the median and the p90, overall and per subgroup, a capped reference counted at its upper bound;
  - the counts against 2×, 3× and 5× (a capped reference counted only where its bound settles the
    count, and marked undecided otherwise), E94 against the reference, seconds, process overhead, the
    loads and the order split's test-touching counts.

  The write-up says which of the first run's figures come from elsewhere: the per-PR summaries' timing blocks,
  select.py's stderr, the pilot, a hand recount and the VM's logs.
- `compare.py` sets the two rounds side by side: each PR's two readings and their mean, the run-to-run spread, the
  order effect on the same PR, a bootstrap over the PRs, and the change against the two earlier runs.

## What "cold" means here

- Both measurements start from an empty build directory, with SwiftPM's shared caches already holding
  every dependency.
- No network fetch is timed, so the ratio is about compute, not about downloads.
- The reference runs in the account's own environment, with one `swift test` invocation, as a developer
  runs it. revid runs one `swift test` per framework the arm's tests use (Swift Testing; XCTest with
  `--parallel`) under its own test environment. In tuning-1 that was one invocation per pure arm for 25
  of the 28 PRs and two for Forked #20, PureSQL #9 and Wand #61. That difference, and XCTest's
  `--parallel` against the reference's serial run, is part of what the ratio measures.
