# Peak extra disk probe (M0, issue #20: NFR-19)

NFR-19: peak extra disk ≤ 2 worktrees plus build products, with a 5 % tolerance (added after these
runs). Samples the disk use of `revid pr`'s run directory during real runs on five PRs of the M0
real-repository run (`docs/m0-real-repo-run.md`) and compares the peak with the size of the two trees
revid exports plus their cold build products.
Results: `../results/disk.md`.

Where revid writes (read from the code):

- **The run directory** `$TMPDIR/revid-arms/<UUID>/` (`CleanCommand.scratchRoot`, made by
  `SwiftMatrixPipeline.run` and claimed with `owner.pid` by `ScratchRuns.claim`, removed when the run
  ends unless `--keep-workspaces`; `revid clean` removes ones a killed run left). It holds
  `base/workspace` and `head/workspace` (each production revision's export, `GitRepository.export`,
  with its `.build`; the hybrid of that revision is swapped into the same workspace, SW-8), per-revision
  logs, and one directory per arm (`R00/`, `R01/`, `R11/`, `R10/`) with a fresh `runs/<n>/` (home, tmp,
  event stream or xUnit file, log) per `swift test` invocation.
- **SwiftPM's lock files** for those workspaces, in `$TMPDIR` (`ScratchRuns.lockFiles`; bytes).
- **Shared SwiftPM caches** (`~/Library/Caches/org.swift.swiftpm`: repository clones and manifests), the
  same as an ordinary `swift build` writes; recorded before and after each run, not counted as revid's
  extra disk. Since `cold-cache.sh`, `sample.sh` also samples them with `~/Library/org.swift.swiftpm`
  (fifth samples column; runs.tsv's last two columns) and passes further arguments to `revid pr`.
- **Crash reports** from ReportCrash in `~/Library/Logs/DiagnosticReports` (probe 2 of the M0 run): not
  sampled here.

| Script | What it does |
|---|---|
| `sample.sh REVID CLONE BASE HEAD OUT LABEL` | Starts `revid pr --format json` on the clone (read only), finds its run directory by `owner.pid`, and every 2 s (plus the time `du` takes) records `du -sk` of it, `du -k -d 1` of its top level, and the volume's `df -k` used delta since the start. One line per run in `OUT/runs.tsv`: exit, wall, samples, peak, peak df delta, SwiftPM cache size before/after, load and `uptime` before/after |
| `reference.sh CLONE BASE HEAD OUT LABEL` | NFR-19's budget: each side written as revid writes a workspace, at a path exactly as long as revid's (`$TMPDIR/revid-xref/<UUID>/<side>/workspace`; since `excess.sh`, earlier references were built in OUT) (`git read-tree` into a private index outside the clone, `git checkout-index --all --prefix=`), `swift package resolve`, a cold `swift build --build-tests --build-system swiftbuild --no-color-diagnostics`; tree, `.build` and total KiB per side in `OUT/reference.tsv` |
| `excess.sh <revid commit>` | In the Tart VM only: what revid's `base/workspace` holds beyond the reference, for `excess.tsv`'s PR: a reference build at revid's path length, the pure arm's two `swift test --skip-build` invocations in it under revid's test environment, and a `--keep-workspaces` revid run, each snapshotted file by file (`snapshot.py`) and compared |
| `snapshot.py list DIR OUT` / `compare A B` | Every file's allocated size under DIR; what B holds beyond A by path |
| `run-all.sh REVID REPOS OUT` | The five PRs one at a time, sample then reference (`ONLY="swift-log-522 ..."` limits it) |
| `summarize.py OUT` | The table in `../results/disk.md` |
| `cold-cache.sh <revid commit> [list]` | In the Tart VM only (`Probes/EnvProbe/Keychain/vm.sh`): a first run with empty SwiftPM caches on the tuning-1 PRs of `cold-cache.tsv` (or the list named, e.g. `cold-cache-2.tsv`, or both concatenated as the results' run did). Moves the guest's caches aside, empties them before each `sample.sh` (tier 2, the corpus build's cutoff and configuration) and each `reference.sh` (on the guest's disk), records their size after each step in `caches.tsv`, and puts the guest's own back |

```bash
R=<scratch>/realrepo/repos
O=<scratch>/m0/disk/out
Probes/CostStudy/disk/run-all.sh .build/release/revid $R $O
python3 -I Probes/CostStudy/disk/summarize.py $O
# the crash-rerun probe's argument-parser repository (102 isolated reruns in R11):
C=<scratch>/m0/crash-rerun/repos/swift-argument-parser
Probes/CostStudy/disk/sample.sh .build/release/revid $C $(git -C $C rev-parse HEAD~1) $(git -C $C rev-parse HEAD) ${O%out}crash swift-argument-parser-crash
Probes/CostStudy/disk/reference.sh $C $(git -C $C rev-parse HEAD~1) $(git -C $C rev-parse HEAD) ${O%out}crash/reference swift-argument-parser-crash
python3 -I Probes/CostStudy/disk/summarize.py ${O%out}crash
# a first run with empty SwiftPM caches, in the VM (stage/in: cold-cache.sh, cold-cache.tsv, sample.sh,
# reference.sh and `git bundle create stage/in/revid.bundle HEAD`):
Probes/EnvProbe/Keychain/vm.sh <stage> cold-cache.sh $(git rev-parse HEAD) cold-cache-all.tsv   # = cold-cache.tsv + cold-cache-2.tsv
Probes/EnvProbe/Keychain/vm.sh <stage> excess.sh $(git rev-parse HEAD)   # stage/in: excess.sh, snapshot.py, excess.tsv, revid.bundle
python3 -I Probes/CostStudy/disk/summarize.py <stage>/out
```

`du` reports allocated blocks; APFS clones and sparse files are counted at their allocated size.
A peak shorter than one sampling interval can be missed. The `df` delta counts every process on the
volume and is shown only beside the run directory's own figure.
