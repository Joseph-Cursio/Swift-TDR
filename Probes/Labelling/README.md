# Labelling the random-sample corpus

The scripts behind [the labelling guide](../../docs/corpus/labelling-guide.md) (E118). Their manual is
[the coordinator's](../../docs/corpus/labelling-coordinator.md); the guide itself, which labellers get, does not
mention them.

- `pilot.py`: the pilot's PRs and their replacements, by a fixed SHA-256 walk. The output is committed as
  `docs/corpus/labelling/<draw>/pilot.tsv`, without the cells (revid output, printed to standard error).
- `packets.py`: blind packets for two labellers, in two phases (commit marks, then PR types). It writes each commit's
  diff with no git metadata, blank forms, the adjudicator's copy of the diffs, and the coordinator's key. It reads
  git objects only and runs nothing from a clone.
- `merge.py`: the returned forms into the keys (the run sheet's VA-7 columns and `commit-marks.tsv`), plus
  agreement, minutes and the two adjudication forms.

Packets hold third-party code, so they are written outside every git work tree and never committed. The labels are
human judgements: neither a revid author nor an AI assistant fills them in.
