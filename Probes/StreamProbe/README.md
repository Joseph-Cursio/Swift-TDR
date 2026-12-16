# StreamProbe: the M0 channel probe

One test per outcome shape that revid's Swift readers map (PRD SW-1, SW-1a, SW-1b, SW-3,
SW-19, NO-3): passes, assertion and `#require` failures, `Issue.record`, thrown errors,
failures in setup and in helpers, skips, known issues (recorded, not recorded, intermittent),
warnings, cancellation, parameterised tests, nested suites, a free function, a trap, and the
XCTest equivalents.

```bash
./run.sh
```

`run.sh` copies the package to `/private/tmp/revid-stream-probe`, builds it, and writes what
`swift test` reported to `Captures/swift-<toolchain>/`: the event stream at versions 6.4, 6.3
and 0, a crash stream, and XCTest `--parallel` xUnit with its console. Every run fails by
design. The root package's tests read these captures; what they show is summarised in
[../../docs/execution-decisions.md](../../docs/execution-decisions.md) under "M0 findings".
Keep the work directory at its default: the reading tests expect that package root.

```bash
./run-linux.sh                                                    # SW-26: the same in the official Swift image (Docker)
python3 -I compare-platforms.py <captures A> <captures B>          # OQ-11: two capture directories, record by record
```

`run-linux.sh` writes `Captures/swift-<toolchain>-linux/`. Four XCTest probes use Apple-only API and one is a nested class, which does not
build on Linux (`nested-class-build.txt` has the error): `run.sh` blanks them in its copy, so the other probes keep their line numbers.
The results are in [../../docs/m0-measurements.md](../../docs/m0-measurements.md), "SW-26, OQ-11: the event stream on Linux".

This package is not part of the root package and is not linted.

## The M0 [U] items these captures answer (§16 M0)

- **`stack_frames` for Swift Testing (WL-1, §11.2).** WL-1 reads a stack only for ERROR and
  CRASH cells, so the evidence is the thrown error: at 6.3 and 6.4, `throwsError()` (an uncaught
  throw, ERROR) has an issue with only `isFailure`, `isKnown`, `severity` and `sourceLocation`, and
  none of the 18 `issueRecorded` events in `stream-6.4.jsonl` has a backtrace key. At version 0 the
  same issue carries the underscored `_backtrace` and `_error`, which SW-2 does not read
  (`stack-frames.txt`, second part). So `stack_frames` is false for Swift Testing on 6.4.
  `versions.txt` records which versions `swift test` accepts.
- **Where a helper's failure is located (SW-5, NO-3 context).** `failsInHelper()` fails at a
  `#expect` inside a helper. `helper-1`, `helper-6.2` and `helper-99` capture it at stream
  versions 1, 6.2 and experimental 99 (beside `stream-0`, `stream-6.3`, `stream-6.4`). Every
  version locates it at the helper's line 134, never the call at line 140. Versions 0, 1, 6.2
  (record version `0`) and 99 add `_backtrace`: 27 bare return addresses with no image list
  (`stack-frames.txt`, first part).
- **The SW-1a known-issue shape.** `knownIssueNotRecorded()` in `stream-6.4.jsonl`: one
  `issueRecorded` with `isFailure: true, isKnown: false` and the message "Known issue was not
  recorded"; `knownIssueRecorded()` reads `isFailure: false, isKnown: true`; the intermittent
  variants. The XCTest side (strict unmatched `XCTExpectFailure`) is in `xctest-parallel.xml` and
  its console.
- **A trap in a Swift Testing process (SW-19).** `crash-6.4.jsonl` ends without `testEnded` or
  `runEnded`; `xctest-crash.*` shows the `--parallel` XCTest side. What an isolated rerun leaves
  behind (stderr, crash reports, `SWIFT_BACKTRACE`) is [../CrashProbe](../CrashProbe/README.md).
