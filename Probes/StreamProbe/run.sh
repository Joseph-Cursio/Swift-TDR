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
/usr/bin/python3 -I - "$out" > "$out/stack-frames.txt" <<'PY'
import json, os, sys
out = sys.argv[1]
print("failsInHelper() (the call is OutcomeProbes.swift:140's body, the #expect is in the helper at line 134)")
for name in ["stream-0", "helper-1", "helper-6.2", "stream-6.3", "stream-6.4", "helper-99"]:
    for line in open(os.path.join(out, name + ".jsonl"), encoding="utf-8"):
        record = json.loads(line)
        payload = record.get("payload", {})
        if payload.get("kind") == "issueRecorded" and "failsInHelper" in payload.get("testID", ""):
            issue = payload["issue"]
            backtrace = issue.get("_backtrace")
            frames = len(backtrace) if isinstance(backtrace, list) else 0
            sample = backtrace[0] if frames else None
            print("%-11s record version %-6s issue keys %s; sourceLocation line %s; _backtrace: %s"
                  % (name, json.dumps(record.get("version")), sorted(issue), issue["sourceLocation"]["line"],
                     "%d frames, first %s" % (frames, json.dumps(sample, sort_keys=True)) if frames else "absent"))
            break
# WL-1 reads [stack] only for ERROR and CRASH cells, so the thrown-error issues are the evidence.
print()
print("Errors: throwsError() throws out of the test (an ERROR cell), recordsError() passes an error to Issue.record (FAIL)")
for name in ["stream-0", "stream-6.3", "stream-6.4"]:
    issues = with_backtrace = 0
    for line in open(os.path.join(out, name + ".jsonl"), encoding="utf-8"):
        record = json.loads(line)
        payload = record.get("payload", {})
        if payload.get("kind") != "issueRecorded":
            continue
        issue = payload["issue"]
        issues += 1
        with_backtrace += any("backtrace" in key.lower() for key in issue)
        for test in ["throwsError()", "recordsError()"]:
            if "/" + test in payload.get("testID", ""):
                print("%-11s %-15s issue keys %s" % (name, test, sorted(issue)))
    print("%-11s %d issueRecorded events, %d with a backtrace key" % (name, issues, with_backtrace))
PY
