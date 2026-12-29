# IsolationProbe: what keeps a pull request's tests away from the Mac that runs them

PRD NFR-10 asks M0 to name a macOS isolation mechanism and its cost. **The answer is one throwaway macOS VM per run, with no network
connected.** On a loaded Mac, starting and removing the VM and its slower first run took a median of 81 s together (52–101, n = 5), from a
golden VM prepared by booting it and running the job once. Results and limits:
[docs/m0-measurements.md, "macOS isolation"](../../docs/m0-measurements.md#macos-isolation-nfr-8-nfr-10). Two things to do whichever
script starts a VM:

- **Pass `--no-clipboard`.** By default Tart gives the VM the Mac's clipboard, also with `--no-graphics`.
- **Do not count on Tart's default network.** From it a test reaches the internet and the Mac.

```bash
Probes/IsolationProbe/escape.sh <golden VM> <new scratch dir>                          # what a test can reach, per mechanism
Probes/IsolationProbe/vm-cost.sh <golden VM> <rounds> <new scratch dir> <revid binary>  # the VM's cost; PREPARE=1, PAIR=1, MAC=0
python3 -I Probes/IsolationProbe/summarize.py Probes/IsolationProbe/results/*.tsv
```

| File | What it is |
|---|---|
| `Escape/` | The package whose one test tries each thing and prints `probe <name>: allowed` or `blocked`. It touches only decoys and a `sleep` its caller started |
| `escape.sh`, `guest.sh` | Run it on this Mac (alone, then under each Seatbelt profile) and in two throwaway VMs. `guest.sh` is the VM's half |
| `seatbelt.sb`, `seatbelt-tight.sb` | The profiles. The second also refuses local sockets, which the name resolver answers over, and the clipboard |
| `no-network.py` | Starts `tart run --net-fd=3` with a network card connected to nothing. No administrator rights |
| `vm-cost.sh`, `job.sh` | Time clone, boot, `revid pr` on a planted fixture (twice), stop and delete |
| `private-size.py` | The disk space only that VM uses, not what it shares with the golden VM |
| `results/` | `escape.txt`, and one TSV per timing run (columns in `vm-cost.sh`) |

- Only this repository's code runs. The golden VM is a clone of `ghcr.io/cirruslabs/macos-golden-gate-xcode:27.3` (macOS 27.3, Xcode
  27.3; 83 GB on disk) with 6 CPUs and 10 GB, never booted.
- `escape.sh` contacts 1.1.1.1 and looks up example.com, and asks for port 22 of this Mac from the VM. Inside its VM it changes `pf`, adds an account and starts a launchd job.
- `escape.sh` and `vm-cost.sh` delete the VMs they made, also when interrupted.
