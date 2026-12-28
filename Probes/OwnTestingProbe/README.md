# OwnTestingProbe: packages with a swift-testing of their own

What `swift test` writes when a test target is built with a swift-testing release instead of the toolchain's, and is asked
for the toolchain's event stream version (PRD SW-2; [E124](../../docs/execution-decisions.md)). On Swift 6.4.4 none of the
five releases tried writes version 6.4. revid reports the tests of the four from 0.12 on as INFRA and does not rerun them;
those of 0.10.0 read INFRA only when the run succeeds and leaves no stream file.

```bash
./run.sh
```

- It needs the network, since it fetches swift-testing and swift-syntax, and builds seven packages.
- `OWN_TESTING_WORK=<dir>` builds somewhere else than `/private/tmp/revid-own-testing-probe`. The captures name that path either way.
- `Captures/swift-<toolchain>/own-<release>` has OwnTests (that release) and OldTests (XCTest). `mixed-<release>` has PlainTests
  (the toolchain's swift-testing) too. Each has the stream and the console; `exits.txt` has the exit codes.
- Every run fails: OwnTests has a failing test, and 6.3.2 refuses the version and runs none.
- OldTests adds an empty run at version 6.4 to each stream, so a release that writes nothing still leaves a file.

The `OwnTesting…Tests` and `UnreadRecordScanTests` read the captures. After a change here, run the script again and commit the new ones.
