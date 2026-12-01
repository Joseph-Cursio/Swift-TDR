#!/bin/sh
# M0 probe run (§16 M0): captures what `swift test` reports for every outcome shape revid maps
# (SW-1, SW-1a, SW-1b, SW-3, SW-19). Writes Captures/swift-<version>/ next to this script.
#
# The package is copied to a fixed scratch directory first, so the captured paths name no
# developer's home and the reading tests can use one package root. SwiftPM's per-user temp
# directory is replaced by `$TMPDIR` in the console captures. Reruns still differ in timestamps,
# durations, the order of parallel events and XCTest's ordering, never in the outcomes.
# Every `swift test` here fails by design: the probes cover failing outcomes.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${STREAM_PROBE_WORK:-/private/tmp/revid-stream-probe}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"

rm -rf "$work"
mkdir -p "$work" "$out"
cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$work/"
cd "$work" || exit 1
swift build --build-tests >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }

swift --version > "$out/toolchain.txt" 2>&1
sw_vers >> "$out/toolchain.txt" 2>/dev/null

stream() { # name, version, then swift test arguments
    name=$1; version=$2; shift 2
    rm -f "$out/$name.jsonl"
    swift test --skip-build --event-stream-version "$version" \
        --event-stream-output-path "$out/$name.jsonl" "$@" > "$out/$name.console.txt" 2>&1
    echo "$name: exit $?"
    scrub "$out/$name.console.txt"
}

scrub() { # replaces SwiftPM's per-user temp directory in a console capture
    sed -E 's#/(private/)?var/folders/[^ /]+/[^ /]+/T/#$TMPDIR/#g' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

xunit() { # name, then swift test arguments
    name=$1; shift
    rm -f "$out/$name.xml" "$out/$name-swift-testing.xml"
    swift test --skip-build --parallel --xunit-output "$out/$name.xml" "$@" > "$out/$name.console.txt" 2>&1
    echo "$name: exit $?"
    scrub "$out/$name.console.txt"
}

# Swift Testing: every non-crashing probe, at the stable versions and at the unstable version 0.
stream stream-6.4 6.4 --skip CrashProbeTests
stream stream-6.3 6.3 --skip CrashProbeTests
stream stream-0 0 --skip CrashProbeTests
# A trap kills the test process: the stream ends without testEnded / runEnded (SW-19).
stream crash-6.4 6.4 --filter 'CrashProbeTests\.CrashProbes'
# XCTest under SwiftPM: --parallel xUnit plus the console (SW-3).
xunit xctest-parallel --skip CrashProbeTests
xunit xctest-crash --filter "XCTestCrashProbes|XCTestExitProbes"
