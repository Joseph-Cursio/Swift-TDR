#!/bin/sh
# E124: captures what `swift test` writes for a package whose test target is built with a swift-testing release of its
# own, asked for the toolchain's event stream version. Writes Captures/swift-<version>/ next to this script. Network: it
# fetches swift-testing. The package is copied to a scratch directory; its path reads /private/tmp/revid-own-testing-probe
# in the captures. Reruns differ in timestamps, durations, backtrace addresses and the order of events, never in versions and exit codes.
set -u

here=$(cd "$(dirname "$0")" && pwd)
root=/private/tmp/revid-own-testing-probe
work=${OWN_TESTING_WORK:-$root}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
stream=$(echo "$toolchain" | cut -d. -f1,2)
out="$here/Captures/swift-$toolchain"
mkdir -p "$out" "$work"
work=$(cd "$work" && pwd -P)

scrub() { # the package's own path, plain and as JSON escapes it, and SwiftPM's per-user temp directory
    escaped=$(printf %s "$1" | sed 's#/#\\\\/#g')
    fixed=$(printf %s "$root" | sed 's#/#\\\\/#g')
    sed -E -e "s#$1#$root#g" -e "s#$escaped#$fixed#g" -e 's#/(private/)?var/folders/[^ /]+/[^ /]+/T/#$TMPDIR/#g' "$2"
}

capture() { # name, swift-testing release, then PlainTests if the package has it
    copy="$work/$1"
    mkdir -p "$copy"
    cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$copy/"
    (
        cd "$copy" || exit 1
        export OWN_TESTING_VERSION="$2"
        [ -n "$3" ] && export OWN_TESTING_PLAIN=1
        rm -f events.jsonl
        swift build --build-tests --build-system swiftbuild > build.txt 2>&1 || { echo "$1: build failed" >&2; exit 1; }
        swift test --skip-build --build-system swiftbuild --disable-xctest --event-stream-output-path "$copy/events.jsonl" \
            --event-stream-version "$stream" > console.txt 2>&1
        echo "$1: exit $?"
    )
    rm -f "$out/$1.jsonl"
    [ -f "$copy/events.jsonl" ] && scrub "$copy" "$copy/events.jsonl" > "$out/$1.jsonl"
    scrub "$copy" "$copy/console.txt" > "$out/$1.console.txt"
}

{
    capture own-0.10.0 0.10.0 ""
    capture own-0.12.0 0.12.0 ""
    capture own-0.99.0 0.99.0 ""
    capture own-6.2.4 6.2.4 ""
    capture own-6.3.2 6.3.2 ""
    capture mixed-0.99.0 0.99.0 plain
    capture mixed-6.3.2 6.3.2 plain
} | tee "$out/exits.txt"
swift --version > "$out/toolchain.txt" 2>&1
