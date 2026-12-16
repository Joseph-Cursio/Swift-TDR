#!/bin/sh
# M0 probe run (§16 M0): captures what `swift test` reports for every outcome shape revid maps
# (SW-1, SW-1a, SW-1b, SW-3, SW-19). Writes Captures/swift-<version>/ next to this script.
#
# The package is copied to a fixed scratch directory first, so the captured paths name no
# developer's home and the reading tests can use one package root. SwiftPM's per-user temp
# directory is replaced by `$TMPDIR` in the console captures. Reruns still differ in timestamps,
# durations, the order of parallel events and XCTest's ordering, never in the outcomes.
# Every `swift test` here fails by design: the probes cover failing outcomes.
# The helper-* captures, stack-frames.txt and versions.txt answer WL-1's stack_frames question: the
# helper failure at stream versions 1, 6.2 and experimental 99, and which versions are accepted.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${STREAM_PROBE_WORK:-/private/tmp/revid-stream-probe}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"
linux=false
if [ "$(uname -s)" = Linux ]; then
    linux=true
    out="$out-linux"
fi

rm -rf "$work"
mkdir -p "$work" "$out"
cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$work/"
cd "$work" || exit 1
if $linux; then
    # XCTExpectFailure and NSException are Apple-only (SW-26). Their tests are blanked in the copy,
    # not removed, so every other probe keeps its line number and the captures compare with macOS's.
    for name in testExpectedFailure testUnmatchedStrictExpectedFailure testStrictWithoutReason testObjectiveCException; do
        sed -i "/func $name()/,/^    }\$/s/.*//" Tests/XCTestProbeTests/XCTestProbes.swift
    done
    # SwiftPM's generated Linux entry point names a nested XCTestCase class without its outer type, so
    # the test build fails. The error is kept as evidence; then the nested class is blanked too.
    swift build --build-tests 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | grep -E '^[^ ]+:[0-9]+:[0-9]+: error: ' \
        | sort -u > "$out/nested-class-build.txt"
    sed -i '/final class Nested/,/^    }$/s/.*//' Tests/XCTestProbeTests/XCTestProbes.swift
fi
swift build --build-tests >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }

swift --version > "$out/toolchain.txt" 2>&1
if $linux; then
    grep -E '^(NAME|VERSION)=' /etc/os-release >> "$out/toolchain.txt"
    uname -srm >> "$out/toolchain.txt"
else
    sw_vers >> "$out/toolchain.txt" 2>/dev/null
fi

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

# stack_frames (WL-1, §11.2): the failure inside a helper at every version swift test accepts, and
# what each version's issue object carries. 0 is above (stream-0); 99 needs the experimental flag.
stream helper-1 1 --filter 'HelperProbes/failsInHelper'
stream helper-6.2 6.2 --filter 'HelperProbes/failsInHelper'
rm -f "$out/helper-99.jsonl"
swift test --skip-build --experimental-event-stream-version 99 \
    --event-stream-output-path "$out/helper-99.jsonl" --filter 'HelperProbes/failsInHelper' \
    > "$out/helper-99.console.txt" 2>&1
echo "helper-99: exit $?"
scrub "$out/helper-99.console.txt"
{
    for flag in --event-stream-version --experimental-event-stream-version; do
        for version in 6.5 99; do
            printf '%s %s: ' "$flag" "$version"
            swift test --skip-build "$flag" "$version" --event-stream-output-path "$work/rejected.jsonl" \
                --filter 'HelperProbes/failsInHelper' 2>&1 \
                | grep -m 1 -E 'experimental|Invalid value|Test run started' | sed 's/.*Test run started.*/accepted/'
        done
    done
} > "$out/versions.txt"
# The Swift container image has no Python, so there run-linux.sh writes this file from the host.
if command -v python3 >/dev/null 2>&1; then
    python3 -I "$here/stack-frames.py" "$out" > "$out/stack-frames.txt"
fi
