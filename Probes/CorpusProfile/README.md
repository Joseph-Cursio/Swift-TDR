# CorpusProfile

M0's figures for one corpus draw, computed from the draw's committed records only. The script reads no
network, no clone and no build output beyond `docs/corpus/`, and runs nothing from a corpus repository.

```bash
python3 -I Probes/CorpusProfile/summarize.py tuning-1 > Probes/CorpusProfile/results/tuning-1.md
```

It reads these files:

- `docs/corpus/draws/<draw>/draw.json`
- `docs/corpus/draws/<draw>/screen.json`
- `docs/corpus/draws/<draw>/build.json`
- `docs/corpus/draws/<draw>/build-timing.json`
- `docs/corpus/frame.json`
- `docs/rules.md`, for the suspicious-or-above rules and the classes each reads

It prints the figures in this order:

- buildability by cause (§16 M0);
- EX-10's cutoff outcomes (E81);
- the hybrid-gating share (SW-9);
- the static class frequencies, with each suspicious-or-above rule's firing-rate upper bound (VA-3, §13.3);
- VA-7's test-change share;
- VA-9 (a) and (d);
- the evaluation pool's yield;
- the tier-0 build cost.

Two runs on the same records print the same bytes. `docs/m0-measurements.md` ("tuning-1") reads the
results and gives the caveats: Wilson and cluster intervals, tuning-split figures never being precision,
and the bounds being bounds.

## `va1/`: the Indeterminate share (VA-1, SM-5)

`results/va1-tuning-1.md` has each PR's share, `docs/m0-measurements.md` the answer ("Indeterminate share").
`run.sh` builds and runs third-party code, inside a container with no host folder mounted. swift-homomorphic-encryption took 53 minutes; `LIMIT` (3,600 s)
is the time allowed per PR. The labels run are those in `results/va1-tuning-1-runs.tsv`; `MODE=classify` took all 55. `va7/`'s macOS run
also writes a Tier 2 report per PR, and `summarize.py` prefers those to the Linux runs.

```bash
python3 -I Probes/CorpusProfile/va1/select.py tuning-1 > Probes/CorpusProfile/va1/sample-tuning-1.tsv
Probes/CorpusProfile/va1/run.sh <reports dir> <label ...>                  # Docker, network; Tier 2, ~2 h 10 min for 33 PRs
MODE=classify Probes/CorpusProfile/va1/run.sh <classes dir> <label ...>    # builds revid only
python3 -I Probes/CorpusProfile/va1/condense.py runs <reports dir> > Probes/CorpusProfile/results/va1-tuning-1-runs.tsv
python3 -I Probes/CorpusProfile/va1/condense.py classes <classes dir> > Probes/CorpusProfile/results/va1-tuning-1-classes.tsv
python3 -I Probes/CorpusProfile/va1/condense.py runs <va7's reports> > Probes/CorpusProfile/results/va1-tuning-1-runs-macos.tsv
python3 -I Probes/CorpusProfile/va1/summarize.py tuning-1 > Probes/CorpusProfile/results/va1-tuning-1.md
```

## `va7/`: changed-line coverage (VA-7, WL-5, SM-13)

How much of each PR's changed production code its own test suite runs. The definitions below were written before any
figure was read, except the platform rule.

- **Population:** the 52 tuning-1 PRs (28 repositories) that change a production path (IN-6), have a test target at the
  head, and build on both landed sides with no repair. `select.py` prints them. PRs that change production code without
  a test target, or do not build, are counted beside every figure, not dropped.
- **Runs:** one instrumented build per side, then one run of each test channel in revid's test environment (WL-5: one
  run per side). Pins come from a `revid pr` run at EX-10's cutoff, which is skipped where both sides commit a
  `Package.resolved`. For HTMLKit #211 and #215 SwiftPM refused the cutoff's pins on macOS, so theirs are without a cutoff.
- **Changed lines:** `git diff -U0` between the landed commits, without rename detection for the content. A hunk that
  adds lines counts its added lines on the head side. A hunk that only deletes counts its deleted lines on the base side.
- **Executable:** llvm-cov reports a count for the line, in a test bundle or in the changed file's own object file, so
  code that no test links counts as not run. Blank and comment-only lines do not count, though llvm-cov gives them the
  count of the code around them; the figure with them is given too.
- **A PR's coverage** is its executed over its executable changed lines, both sides together. A PR with no executable
  changed line has none and is counted apart. A PR whose build or test run did not finish is incomplete, not 0 %.
- **Platform:** the macOS result counts, because all 52 PRs build there. The Linux result counts only where macOS has none
  or is incomplete and Linux is measured, and the table then says so. PRs measured on both are compared. This rule was
  written after the Linux figures were known and before any macOS figure.
- **Read as:** coverage shows execution, not checking.

```bash
python3 -I Probes/CorpusProfile/va7/select.py tuning-1 > Probes/CorpusProfile/va7/sample-tuning-1.tsv
```

`run.sh` runs `guest.sh` in a Linux container, `macos.sh` runs it in a macOS VM (started by `Probes/EnvProbe/Keychain/vm.sh <stage dir>
macos.sh guest.sh <label ...>`; about 11 hours for the 52 PRs). `summarize.py` counts:

```bash
python3 -I Probes/CorpusProfile/va7/summarize.py condense <results dir ...> > Probes/CorpusProfile/results/va7-tuning-1-runs-macos.tsv
python3 -I Probes/CorpusProfile/va7/summarize.py report tuning-1 Probes/CorpusProfile/results/va7-tuning-1-runs-macos.tsv > Probes/CorpusProfile/results/va7-tuning-1.md
```

The Linux run fills no gap, since what macOS left incomplete is incomplete or not run there too. The sample's `mutation` column fixes the mutation subsample before any coverage is
known.
