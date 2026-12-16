# XCTestConsoleProbe: XCTest's console on macOS and Linux

The XCTest shapes [StreamProbe](../StreamProbe/README.md) lacks (PRD SW-3, SW-26; E112): the same class and test names in two
targets, thrown and async errors, timeouts, setup and teardown failures, inherited and extension tests, tests that print what
XCTest prints, text left without a line end before each of XCTest's lines (E113), and processes that trap (also deep, and off the main thread), abort, exit or are killed. Every file builds on both platforms.

```bash
./run.sh         # Captures/swift-<version>/
./run-linux.sh   # Captures/swift-<version>-linux/, in the official Swift image (Docker, no network)
```

Both copy the package to `/private/tmp/revid-xctest-probe` first, the package root the reading tests expect
(`Tests/RevidSwiftProfileTests/XCTestConsoleProbeTests.swift`, which lists each test's outcome per platform). Every run fails by design.
Reruns differ in times, addresses and the order of tests, never in the outcomes.

This package is not part of the root package and is not linted.
