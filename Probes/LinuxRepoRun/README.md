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
