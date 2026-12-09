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
