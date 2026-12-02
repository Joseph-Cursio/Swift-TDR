# Peak extra disk (M0, issue #20: NFR-19)

Probe: `Probes/CostStudy/disk/` (README there). Five merged PRs of the M0 real-repository run
(`docs/m0-real-repo-run.md`, SHAs as in its `run-v2.sh`), plus one run of the crash-rerun probe's
argument-parser repository (`crash-rerun.md`). Not the M0 corpus: 5 repositories, one run each,
where §16 M0 asks for at least 10.

| Item | Value |
|---|---|
| Machine | Apple M1, 8 cores, 16 GB, macOS 27.3 (26C5047e), APFS, shared with other jobs |
| Toolchain | Apple Swift 6.4 (swiftlang-6.4.0.34.1), swift-driver 1.168.6 |
| revid | release build of HEAD `30354c6`, `revid pr --base B --head H --format json`, defaults (Tier 2) |
| Sampling | `du -sk` of the run directory `$TMPDIR/revid-arms/<uuid>/` (found by its `owner.pid`) every 2 s plus `du`'s own time: 23–127 samples per run |
| Budget | per side, the tree written as revid writes it (`git read-tree` + `checkout-index`) plus its `.build` after `swift package resolve` and a cold `swift build --build-tests --build-system swiftbuild` (revid's command); budget = base + head |
| Runs | one sampled run and one reference per PR (single observations); one run at a time |
| Date and load | 2026-12-02, 10:40–10:54 (PRs) and 11:04–11:10 (crash repository). 1-minute load average before→after each run in the table (1.5–8.1; the machine was shared) |

Sizes in MiB (`du` KiB ÷ 1024, allocated blocks). "At" is the peak sample's time from the first sample;
"≥ 90 % of peak" the time from the first to the last sample at 90 % of the peak or more. "Hybrids
run" are the hybrid arms with time in E94's block.

## What it shows

- **Within 2 % of the budget, slightly over it in 5 of 6 runs.** Peak ÷ budget had median 1.00, p90
  1.01, max 1.01 over the five PRs (n=5, single observations: 1.006 for argument-parser 961, 1.012 for
  case-paths 248), and 1.018 for the crash repository (n=1). NFR-19 reads "≤ 2 worktrees plus build
  products": it holds only if the hybrids' extra test objects count as build products, and the few
  MiB of per-arm run files are outside the strict budget. Whether that is a pass, or the bound needs a
  tolerance, is for the PRD owner.
- **The peak is the two workspaces,** `base/workspace` and `head/workspace`, each an export plus its
  `.build`. Everything else in the run directory (per-arm `runs/<n>/` homes, tmp directories, event
  streams, xUnit files and logs) reached at most 6.4 MiB over all samples on the PRs (case-paths) and
  8.2 MiB in the crash run, 1–3 MiB at the peak sample (the breakdown column shows only entries of
  at least 1 MiB). The rest of the excess is the hybrids' extra test objects in the same `.build`
  (SW-8 swaps the other revision's test roots into a workspace and rebuilds). In swift-log 522 revid
  skipped R10, so that PR's peak holds one hybrid swap only, and its 1.00 is not evidence about
  hybrid objects.
- **Build products are the whole budget.** The trees are 0.4–2.5 MiB a side; `.build` is 104–1,050
  MiB a side. case-paths 248 builds swift-syntax in both workspaces: 2,123 MiB peak for a 0.8 MiB
  pair of trees.
- **Both workspaces coexist from the head build to the end of the run** (≥ 90 % of the peak for
  22–121 s of 53–221 s), because each revision's hybrid is hosted in its own workspace after both pure
  arms. A swap shows as a dip of 3–63 MiB in that workspace (the swapped test products deleted) before the rebuild.
- **The run directory was removed at the end of every run** (`run_dir=removed`), as NFR-7 and
  `SwiftMatrixPipeline.run` intend; nothing was left under `revid-arms`.
- **Outside the run directory:** the shared SwiftPM cache (`~/Library/Caches/org.swift.swiftpm`,
  2,533 MiB) did not change in any run (every dependency was already cached; a first run on a machine
  adds the dependencies' clones there, as any `swift build` does). The volume's `df` delta peaked within
  −235 to +51 MiB of the run directory's figure, other jobs included. ReportCrash wrote 52 reports
  (2.0 MiB) to `~/Library/Logs/DiagnosticReports` during the crash-rerun probe's 14 runs.
- **Not audited:** `$TMPDIR` outside `revid-arms` and Foundation's temporary directory. On macOS a
  test's writes to `NSTemporaryDirectory()` land in the developer's own temporary directory (E15), and
  each `swift test` creates a SwiftPM `TemporaryDirectory.*` there; about 1,500 of them appeared in
  `$TMPDIR` during the crash-rerun and disk probes' window, consistent with their roughly 1,300 `swift
  test` runs but not attributed (other jobs ran too). A run stopped mid-build left two SwiftPM lock
  files in `$TMPDIR` once (`crash-rerun.md`). So "revid left nothing behind" holds for the run
  directory and the SwiftPM cache only.

## Per PR

| PR | revid exit | Wall (s) | Samples | Load before→after | Hybrids run | Peak run dir (MiB) | At (s) | ≥ 90 % of peak (s) | Peak breakdown, entries ≥ 1 MiB (MiB) | Other run files, max over samples (MiB) | df delta peak (MiB) | Trees base + head (MiB) | .build base + head (MiB) | Budget: 2 trees + .build (MiB) | Peak ÷ budget | SwiftPM cache before→after (MiB) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-log-522 | 0 | 53 | 23 | 1.52→3.60 | R01 | 211 | 45 | 22 | base 106, head 103 | 1.2 | 214 | 0.9 + 0.9 | 105 + 104 | 211 | 1.00 | 2533→2533 |
| swift-numerics-352 | 0 | 117 | 52 | 3.68→3.99 | R01+R10 | 319 | 111 | 73 | base 158, head 159 | 1.2 | 326 | 0.6 + 0.6 | 158 + 158 | 317 | 1.00 | 2533→2533 |
| swift-async-algorithms-451 | 0 | 164 | 69 | 5.05→5.32 | R01+R10 | 553 | 154 | 107 | R11 1, base 275, head 275 | 2.7 | 541 | 1.8 + 1.8 | 275 + 276 | 555 | 1.00 | 2533→2533 |
| swift-argument-parser-961 | 0 | 186 | 80 | 5.44→5.84 | R01+R10 | 701 | 176 | 121 | R00 1, R11 2, base 349, head 348 | 4.4 | 706 | 2.5 + 2.5 | 346 + 346 | 697 | 1.01 | 2533→2533 |
| swift-case-paths-248 | 0 | 221 | 91 | 5.63→3.55 | R01+R10 | 2123 | 139 | 101 | base 1044, head 1046 | 6.4 | 1888 | 0.4 + 0.4 | 1048 + 1050 | 2098 | 1.01 | 2533→2533 |

Peak ÷ budget: median 1.00, p90 1.01 (nearest rank), max 1.01, n=5

## Crash-rerun repository (102 isolated reruns in R11)

| PR | revid exit | Wall (s) | Samples | Load before→after | Hybrids run | Peak run dir (MiB) | At (s) | ≥ 90 % of peak (s) | Peak breakdown, entries ≥ 1 MiB (MiB) | Other run files, max over samples (MiB) | df delta peak (MiB) | Trees base + head (MiB) | .build base + head (MiB) | Budget: 2 trees + .build (MiB) | Peak ÷ budget | SwiftPM cache before→after (MiB) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| swift-argument-parser-crash | 0 | 298 | 127 | 8.13→3.16 | R01 | 714 | 288 | 215 | R11 7, base 357, head 349 | 8.2 | 765 | 2.5 + 2.5 | 348 + 348 | 702 | 1.02 | 2533→2533 |

Peak ÷ budget: median 1.02, p90 1.02 (nearest rank), max 1.02, n=1
