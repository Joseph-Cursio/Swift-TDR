#!/bin/sh
# M0 probe run (§16 M0): what an isolated CRASH rerun leaves behind (EX-9, SW-19). Runs the trapping
# test alone on each channel (Swift Testing with the 6.4 event stream; XCTest with --parallel and
# xUnit, as revid does), directly and under revid's test environment (EX-11), each without and with
# SWIFT_BACKTRACE=enable=yes,interactive=no. Writes Captures/swift-<version>/ next to this script:
# per case the console, the event stream or xUnit file, and a summary of any crash report that
# appeared in ~/Library/Logs/DiagnosticReports (presence, delay, which frames are symbolicated;
# the .ips itself is never copied). summary.txt is the table over all cases.
#
# Captured paths are scrubbed: the account's home reads <home>, the work directory <work>, the
# per-user /var/folders directory <darwin-user-dir>, the host name <host>, the account name <user>.
# Every `swift test` here fails by design. Timings and load averages go to $work/run-log.txt, not
# to the captures; the previous run's log is copied to $work.logs/ before $work is recreated.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${CRASH_PROBE_WORK:-/private/tmp/revid-crash-probe}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"
account_home=$(dscl . -read "/Users/$(id -un)" NFSHomeDirectory | sed 's/^NFSHomeDirectory: //')
reports="$account_home/Library/Logs/DiagnosticReports"
log="$work/run-log.txt"
wait_for_reports=${CRASH_PROBE_WAIT:-20}

if [ -f "$log" ]; then # keep the previous run's timings so runs can be pooled
    mkdir -p "$work.logs"
    cp "$log" "$work.logs/run-log.$(date +%Y%m%dT%H%M%S).txt"
fi
rm -rf "$work"
mkdir -p "$work" "$out"
rm -f "$out"/*.txt "$out"/*.jsonl "$out"/*.xml
cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$work/"
cd "$work" || exit 1
swift build --build-tests --build-system swiftbuild >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }

swift --version > "$out/toolchain.txt" 2>&1
sw_vers >> "$out/toolchain.txt" 2>/dev/null

now() { /usr/bin/python3 -I -c 'import time; print("%.3f" % time.time())'; }

json_escaped() { printf '%s' "$1" | sed 's#/#\\\\/#g'; } # a path as JSON spells it, as a sed pattern

scrub() { # file: replaces personal and run-specific paths in place, raw and JSON-escaped
    sed -E \
        -e "s#$account_home#<home>#g" -e "s#$(json_escaped "$account_home")#<home>#g" \
        -e "s#$work#<work>#g" -e "s#$(json_escaped "$work")#<work>#g" \
        -e "s#${work#/private}#<work>#g" -e "s#$(json_escaped "${work#/private}")#<work>#g" \
        -e 's#/(private/)?var/folders/[^ /"]+/[^ /"]+/#<darwin-user-dir>/#g' \
        -e "s#$(hostname -s)#<host>#g" -e "s#$(id -un)#<user>#g" \
        "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

# revid's test environment (SwiftDeterminismControls.testEnvironment): only what finds the
# toolchain passes through; a fresh HOME / CFFIXED_USER_HOME / TMPDIR; the pinned variables.
revid_env() { # directory, then NAME=VALUE... and the command
    dir=$1; shift
    mkdir -p "$dir/home" "$dir/tmp"
    for variable in DEVELOPER_DIR TOOLCHAINS SDKROOT USER LOGNAME; do
        eval "value=\${$variable-}"
        [ -n "$value" ] && set -- "$variable=$value" "$@"
    done
    env -i PATH="${PATH:-/usr/bin:/bin:/usr/sbin:/sbin}" HOME="$dir/home" CFFIXED_USER_HOME="$dir/home" \
        TMPDIR="$dir/tmp/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=en_US_POSIX "$@"
}

crash_case() { # name, environment (direct | revid), backtrace (off | on), channel (swift-testing | xctest)
    name=$1; mode=$2; backtrace=$3; channel=$4
    dir="$work/runs/$name"
    mkdir -p "$dir"
    if [ "$channel" = swift-testing ]; then
        set -- swift test --skip-build --build-system swiftbuild --disable-xctest \
            --event-stream-version 6.4 --event-stream-output-path "$dir/events.jsonl" \
            --filter '^CrashSwiftTestingTests\.CrashProbes/traps\(\)'
    else
        set -- swift test --skip-build --build-system swiftbuild --parallel --disable-swift-testing \
            --xunit-output "$dir/xunit.xml" --filter '^CrashXCTestTests\.XCTestCrashProbes/testTraps$'
    fi
    [ "$backtrace" = on ] && set -- SWIFT_BACKTRACE=enable=yes,interactive=no "$@"
    ls "$reports" > "$dir/reports-before.txt" 2>/dev/null
    echo "$name start: $(uptime)" >> "$log"
    start=$(now)
    if [ "$mode" = revid ]; then
        revid_env "$dir" "$@" > "$dir/console.txt" 2>&1
    else
        env "$@" > "$dir/console.txt" 2>&1
    fi
    status=$?
    end=$(now)
    echo "$name end: $(uptime)" >> "$log"
    echo "$name: exit $status, wall $(echo "$end - $start" | bc) s" | tee -a "$log"
    # ReportCrash writes asynchronously: wait until a report appears, then a little longer.
    waited=0; seen=0
    while [ "$waited" -lt "$wait_for_reports" ]; do
        sleep 1; waited=$((waited + 1))
        ls "$reports" > "$dir/reports-after.txt" 2>/dev/null
        if comm -13 "$dir/reports-before.txt" "$dir/reports-after.txt" | grep -q '\.ips$'; then
            seen=$((seen + 1))
            [ "$seen" -ge 4 ] && break
        fi
    done
    comm -13 "$dir/reports-before.txt" "$dir/reports-after.txt" | grep '\.ips$' | sed "s#^#$reports/#" > "$dir/new-reports.txt"
    cp "$dir/console.txt" "$out/$name.console.txt"
    [ -f "$dir/events.jsonl" ] && cp "$dir/events.jsonl" "$out/$name.jsonl"
    [ -f "$dir/xunit.xml" ] && cp "$dir/xunit.xml" "$out/$name.xml"
    /usr/bin/python3 -I "$here/summarize.py" case "$name" "$mode" "$backtrace" "$channel" "$status" \
        "$start" "$end" "$dir" > "$out/$name.crash-reports.txt"
    for file in "$out/$name".*; do scrub "$file"; done
}

crash_case st-direct direct off swift-testing
crash_case st-direct-backtrace direct on swift-testing
crash_case st-revid revid off swift-testing
crash_case st-revid-backtrace revid on swift-testing
crash_case xc-direct direct off xctest
crash_case xc-direct-backtrace direct on xctest
crash_case xc-revid revid off xctest
crash_case xc-revid-backtrace revid on xctest

/usr/bin/python3 -I "$here/summarize.py" table "$out" > "$out/summary.txt"
scrub "$out/summary.txt"
if grep -rlE "/Users/|$(id -un)" "$out" >/dev/null; then
    echo "unscrubbed home path or account name in the captures:" >&2
    grep -rlE "/Users/|$(id -un)" "$out" >&2
    exit 1
fi
