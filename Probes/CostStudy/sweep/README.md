# VA-8: what a commit-by-commit sweep costs

VA-8 asks whether per-commit runs are cheap enough for commit review to be a first-class view: the sweep of CM-18
against the PR-level Tier 2 run. This probe measures that, and the share of PRs with at least 2 buildable commits,
on the corpus draw tuning-1. It does not judge which histories are curated. People do that (VA-8's second bullet).

revid has no sweep yet (CM-2). The probe puts one together from parts it can time, so every sweep figure is a
reconstruction, not the timing of a feature.

```bash
# 1. The commit histories (host; git objects and `revid classify` only, builds nothing; ~12 min)
python3 -I Probes/CostStudy/sweep/history.py <clones> .build/release/revid > Probes/CostStudy/sweep/history-tuning-1.tsv
# 2. The sample
python3 -I Probes/CostStudy/sweep/select.py Probes/CostStudy/sweep/history-tuning-1.tsv > Probes/CostStudy/sweep/sample-tuning-1.tsv
# 3. The run (VM only: it builds and tests third-party code; ~5 h). <stage>/in holds guest.sh, sample.tsv,
#    history.tsv, clones/ and revid.bundle (`git bundle create <stage>/in/revid.bundle HEAD`); <stage>/out is empty
Probes/EnvProbe/Keychain/vm.sh <stage> guest.sh <revid commit>
# 4. The table, from the committed results (or from <stage>/out)
python3 -I Probes/CostStudy/sweep/summarize.py Probes/CostStudy/sweep/history-tuning-1.tsv \
    Probes/CostStudy/sweep/sample-tuning-1.tsv Probes/CostStudy/sweep/results \
    Probes/CostStudy/sweep/results/record.tsv > Probes/CostStudy/results/va8.md
```

The table is `Probes/CostStudy/results/va8.md`. The write-up is in `docs/m0-measurements.md`, section "VA-8: the
commit sweep against the PR-level tier 2 run".

## Files

- `history.py`: every drawn PR's own commits, from the PR branch, with each commit's static classification.
- `select.py`: the PRs to walk, and how. 33 are costed (`cost`), 17 only built (`build`).
- `guest.sh`: the run, in the VM. For each costed PR:
  1. `revid pr --tier 2` on the whole PR, cold. This is the denominator.
  2. The walk: the commit before the PR's first (the anchor) built cold, then each commit checked out over it, built
     incrementally and tested. These are the sweep's pure arms.
  3. `revid pr` on each commit that moves a row (tier 2), or whose tests fail (tier 0). Only its hybrids, EX-5 repeats
     and EX-9 reruns and its analysis time (classification and findings) count towards the sweep.
- `summarize.py`: adds the parts up. Its docstring defines each part.
- `results/`: the run of 2026-12-15 at 387be53.
  - `timings.tsv`, `states.tsv`, `windows.tsv`, `meta.txt`, `done.txt`: as `guest.sh` wrote them.
  - `reports.jsonl`: the per-run summaries `guest.sh` wrote as `<n>.json` and `<n>-w<k>.json`, one per line.
  - `record.tsv`: one line per drawn PR. Its `curated` column is empty, for the labellers.
  - The logs stayed outside the repository.
  - `nfr15-overlap.md`: `nfr15-overlap.py`'s output.
- `setup/`: the keychain setup's cost per test process (below).
- `nfr15-overlap.py`: tier 2 before and after E109, on the 14 PRs the NFR-15 study also timed.

## The keychain setup

revid's time around a test process is longer than the walk's by a median of 5.1 s (71 pairs: the same tree, the same
`swift test` arguments). A sweep built into revid would pay it on every commit, so `summarize.py` adds that median to
each of the walk's test runs. It also charges revid's time around builds: the measured 1.6 s for the cold one (29
pairs) and 0.68 s, a supervised `/usr/bin/true`, for each of the others. The "as walked" figures leave all of it out.

`setup/guest.sh` times the likely cause on its own, in the same VM (2026-12-15, 387be53, 512 processes in the guest):

| What | Median | Range | n |
|---|---|---|---|
| E109's five `security` commands in one shell, as the walk runs them | 0.07 s | 0.07–0.08 s | 20 |
| The five, each through `SupervisedProcess`, as revid runs them | 3.51 s | 2.84–3.75 s | 20 |
| The five in one `sh`, through `SupervisedProcess` | 0.67 s | 0.57–0.72 s | 20 |
| `/usr/bin/true` through `SupervisedProcess` | 0.68 s | 0.60–0.79 s | 20 |
| One `ps`, as `ProcessSession` starts it | 0.17 s | 0.09–0.18 s | 20 |
| In real `revid pr` runs: the first command's log to the test console's creation | 4.45 s | 4.05–4.92 s | 15 |

The difference between 3.5 s alone and 4.45 s in a run is not broken down.

So the keychain work is cheap and its supervision is not. A supervised command that ends at once still waits for one
0.2 s poll and three process listings: two in the first scan, one at exit. The rest of the 5.1 s (about 0.7 s) is not
broken down; one supervised command's overhead, for `swift test` itself, is about that size.

```bash
# <stage>/in: setup/guest.sh, setup/main.swift, revid.bundle, setup/sample.tsv. The corpus clones are already in the guest
Probes/EnvProbe/Keychain/vm.sh <stage> guest.sh <revid commit> sample.tsv
```

In that run one DataLoader #25 test process (R11's first) took 130 s, where the sweep's runs of the same tree took
under 11 s. It was probably stopped by the 120 s watchdog. It was not looked into, and it touches no figure here.
