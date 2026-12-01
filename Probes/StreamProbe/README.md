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

This package is not part of the root package and is not linted.
