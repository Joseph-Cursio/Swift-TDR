# WidthProbe: how many tests are running when a Swift Testing process dies

E101's evidence for rerunning the tests that had started (EX-9, SW-19). One test target in one
Swift Testing process: `AsyncCrowd`, 150 async tests that sleep 300 ms; `SyncCrowd`, 150 sync
tests that sleep 50 ms; and the free function `zTrap()`, which calls `fatalError` 100 ms in when
`TRAP=1`. `run.sh` builds it in a scratch directory and runs it three times under the 6.4 event
stream; `count.py` counts, per stream, the test functions with `testStarted` and no `testEnded`
(the two suite records left out).

```bash
./run.sh            # WIDTH_PROBE_WORK=... for the work directory, WIDTH_PROBE_OUT=... for the captures
python3 -I count.py Captures/swift-6.4/ev1.jsonl Captures/swift-6.4/ev2.jsonl Captures/swift-6.4/ev3.jsonl
```

`Captures/swift-6.4/` holds the three streams of the run E101 cites (Swift 6.4, Apple M1, 8 cores;
the work directory reads `<work>`) and `summary.md`, the table:

| Capture | Functions | Running at the crash | Async | Sync | Trap running |
|---|---|---|---|---|---|
| ev1.jsonl | 301 | 158 | 150 | 7 | yes |
| ev2.jsonl | 301 | 158 | 150 | 7 | yes |
| ev3.jsonl | 301 | 151 | 144 | 6 | yes |

So the tests that had started name the culprit (the trap was running 3 of 3 times), but in an
async target more than 100 of them can be running, and E17's old limit then cut them in key order.
A later rerun of `run.sh` on the same machine gave 145–150 async and 6–7 sync, the trap running
each time. The probe is synthetic: the started-set size of real async packages is unmeasured.
