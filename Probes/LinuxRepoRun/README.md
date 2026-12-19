# LinuxRepoRun: `revid pr` on the same 20 pull requests on Linux and macOS

SW-26 beyond the probe packages. `prs.tsv` lists the 20 PRs of the M0 real-repository run (`docs/m0-real-repo-run.md`): repository, PR, base, head.
What the run found is in `docs/m0-measurements.md`, "Twenty pull requests of real packages".

**This builds and runs third-party code.** Run it only in a virtual machine that holds no credentials, never on an account that has any
(`docs/corpus/README.md` gives the same rule).

`<in>` is a directory shared read-only with the VM. It holds `prs.tsv`, `revid.bundle` (`git bundle create revid.bundle HEAD`) and, for Linux,
`swift-root.tar.gz` (`docker export` of `swift:6.4.4-noble`).

| File | Where it runs | What it does |
|---|---|---|
| `linux-root.sh <in>` | Linux VM, as root | Unpacks the image's file system and prepares it for `chroot` as an unprivileged user |
| `build.sh <in> <work>` | Either VM | Builds revid from the bundle and clones the ten packages |
| `run.sh <in> <work> <round> [pr …]` | Either VM | Runs `revid pr` on each PR, one at a time, and writes the JSON reports to `<work>/out/<round>/` |
| `compare.py <A> <B>` | Anywhere | Compares two directories of reports: a line per PR, then each row that differs; a test that ran on one side only is listed only when it failed there |

On macOS set `DEVELOPER_DIR` to an Xcode with the same Swift version as the Linux image (here Xcode 27.3, Swift 6.4.4); a shared folder breaks Xcode's
symbolic links, so copy it into the VM as a tar archive.

`results/macos-linux.tsv` compares macOS (A) with Linux's second round (B), `results/linux-rounds.tsv` Linux's two rounds. The reports themselves
(about 16 MB a round) are not committed.

The scripts are tidied versions of the ones the run used, with the same `revid pr` command; the Linux rounds also had a limit of 2,400 s per PR, which
none reached. `build.sh` and `run.sh` were tried afterwards on one PR in the macOS VM.

Run of 2026-12-16: revid f9af224, Tart VMs with 6 CPUs and 10 GB on an Apple M1 with 16 GB, one VM at a time.

## `corpus/`: the same comparison on corpus pull requests

78 tuning-1 PRs from 32 repositories: every one whose base and head `corpus build` built on macOS, with a test target and at least one test
in its report, except swift-homomorphic-encryption's three (SW-20's timeout case). Each runs through `revid pr` at Tier 2 in the Linux VM and in the macOS
VM, with the same revid commit, Swift 6.4.4, and `corpus build`'s cutoff and configuration. It needs the corpus clones (`corpus fetch`).

| File | Where it runs | What it does |
|---|---|---|
| `select.py` | Host | Writes the sample, `sample-tuning-1.tsv`, from the draw's committed files |
| `vm.sh linux\|macos <stage> <round> [label …]` | Host | Starts the VM, runs `guest.sh` in it and copies the round's reports back |
| `guest.sh` | Either VM | Builds revid from the bundle and runs it on each PR; keeps the report, the dependency pins and a description of the machine |
| `compare.py <sample> <A> <B> [--a2 …] [--b2 …]` | Host | Compares two rounds: which PRs did not build and why, then each row that differs; with second rounds, whether it repeated |

`<stage>/in` holds `revid.bundle`, `guest.sh`, `../linux-root.sh` and the sample under the name `sample.tsv`.

`results/corpus-macos-linux.tsv` is `compare.py`'s output with both rounds: macOS is A, Linux B. Round 1 ran all 78 PRs on both platforms, round 2
the 11 whose rows differed. The reports are not committed. What the run found is in `docs/m0-measurements.md`, "Seventy-eight corpus pull requests".

Run of 2026-12-18: revid 8c91a71, the same VMs as above. IOS-BLE-Library 25 and swift-chess-neo 2, 7 and 8 were run again the same day with E119's fixes;
`results/corpus-macos-linux.tsv` holds the figures from before them.
