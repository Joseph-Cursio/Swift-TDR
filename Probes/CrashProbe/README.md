# CrashProbe: what an isolated CRASH rerun leaves behind

One trapping test per channel: `fatalError` two production frames down (`Ledger.post` →
`Ledger.validated`), called from a Swift Testing test and an XCTest test. `run.sh` runs each
trapping test alone, as EX-9's isolated rerun does (Swift Testing with the 6.4 event stream and
`--filter` on the runner ID, SW-19; XCTest with `--parallel` and xUnit, EX-12), directly and
under revid's test environment (EX-11), each without and with
`SWIFT_BACKTRACE=enable=yes,interactive=no`: eight cases.

```bash
./run.sh                      # CRASH_PROBE_WORK=... for the work directory, CRASH_PROBE_WAIT=... seconds to wait for a report
```

Per case `Captures/swift-<toolchain>/` holds the console, the event stream (`.jsonl`) or the
xUnit file (`.xml`), and `<case>.crash-reports.txt`: whether a crash report (`.ips`) appeared in
`~/Library/Logs/DiagnosticReports`, how long after `swift test` exited, which process it names,
and which frames of the crashed thread carry a symbol and a file and line. The `.ips` itself is
never copied. `summary.txt` is the table over the eight cases. Paths are scrubbed (`<home>`,
`<work>`, `<darwin-user-dir>`, `<host>`, `<user>`), and the script fails if a `/Users/` path or
the account name is left. Every `swift test` fails by design. The cases run a few seconds apart,
one crashing process each, and in the probe's runs ReportCrash wrote one report per case, so a run
adds eight reports to DiagnosticReports. That says nothing about bursts: on a real package, 32
crashing processes gave only 10 reports (`docs/m0-real-repo-run.md`), so one report per crash
cannot be assumed.

Wall times and load averages go to `$CRASH_PROBE_WORK/run-log.txt`. The work directory is
recreated on every run; the previous run's log is kept first as
`$CRASH_PROBE_WORK.logs/run-log.<time>.txt`, so repeated runs can be pooled. (The committed
captures and `summary.txt` are from one run of eight cases; an earlier run's log was overwritten
before this was added.)

This package is not part of the root package and is not linted.

## The M0 [U] item it answers (§16 M0, EX-9, SW-19)

Whether an isolated CRASH rerun yields a symbolicated production backtrace:

- **stderr, as revid runs it (no `SWIFT_BACKTRACE`):** only the `fatalError` line
  (`CrashLib/Ledger.swift:12: Fatal error: …`) and, for Swift Testing, SwiftPM's "exited with
  unexpected signal code 5". The event stream has `testStarted` and no `testEnded`; xUnit has
  `<failure message="failure">`. No frame.
- **With `SWIFT_BACKTRACE=enable=yes,interactive=no`:** the test process prints a symbolicated
  backtrace on both channels, both production frames and the test frame with file:line:column,
  directly and under revid's environment. `swift` and SwiftPM's own processes add lines saying
  backtrace-on-crash is not supported for privileged executables.
- **Crash reports:** one `.ips` per case (8 of 8 in the committed run), 0.8–1.7 s after
  `swift test` exits (median 0.9 s, n=8), so outside the timed rerun; revid does not wait for it.
  They land in the account's DiagnosticReports even under the home redirect, with or without
  `SWIFT_BACKTRACE`. The crashed thread is symbolicated: both production frames and the test frame
  with file and line. The report names the process (`swiftpm-testing-helper` or `xctest`) and
  carries no display name, runner ID, `swift test` arguments or `fatalError` message, but its
  crashed thread names the test function by symbol and file:line (`CrashProbes.traps()`,
  `XCTestCrashProbes.testTraps()`). That symbol plus the time window could map a report to a
  runner ID. The reports themselves were not kept.
- **Wall time of one isolated rerun** (`swift test --skip-build`, this trivial package, load 2–3):
  median 1.17 s, p90 1.51 s (n=8, all cases of one run). Under revid's environment without
  `SWIFT_BACKTRACE`, the case revid runs: 1.18 s (Swift Testing) and 1.30 s (XCTest), one
  observation each; the revid-environment cases were slower than the matching direct ones in all
  four pairs. Real-package rerun cost is in `Probes/CostStudy/results/crash-rerun.md`.
