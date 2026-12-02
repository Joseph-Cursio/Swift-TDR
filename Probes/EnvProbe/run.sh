#!/bin/sh
# M0 probe run (§16 M0): what a test process sees of its locale, time zone, home, temporary
# directory, preferences and Keychain (§12.6, EX-10, EX-11), directly, under revid's test
# environment, through the real `revid pr`, and with each route that could pin AppleLocale.
# Writes Captures/swift-<version>/ next to this script: one scrubbed JSON report per test process
# (<case>.<framework>.json), each case's console, routes.txt (AppleLocale routes), defaults.txt
# (what `defaults read -g AppleLocale` gives revid's fingerprint) and summary.txt (the table).
#
# Every report adds and deletes a dummy Keychain item (`revid-m0-probe-<UUID>`) and a
# `UserDefaults` suite (`revid-m0-envprobe-<UUID>`) and checks that both are gone. Captured paths
# are scrubbed: the account's home reads <home>, the work directory <work>, the per-user
# /var/folders directory <darwin-user-dir>, the host name <host>, the account name <user>. Load
# averages go to $work/run-log.txt, not to the captures.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${ENV_PROBE_WORK:-/private/tmp/revid-env-probe}
reports=/private/tmp/revid-env-probe-out # EnvReport.outputDirectory
revid=${REVID_BIN:-$here/../../.build/release/revid}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"
account_home=$(dscl . -read "/Users/$(id -un)" NFSHomeDirectory | sed 's/^NFSHomeDirectory: //')
log="$work/run-log.txt"
platform=$(xcrun --show-sdk-platform-path 2>/dev/null)/Developer
helper=$(dirname "$(xcrun --find swift)")/../libexec/swift/pm/swiftpm-testing-helper

rm -rf "$work" "$reports"
mkdir -p "$work" "$out"
rm -f "$out"/*.json "$out"/*.txt
cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$work/"
cd "$work" || exit 1
swift build --build-tests --build-system swiftbuild >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }
products="$work/.build/out/Products/Debug"
st_binary="$products/SwiftTestingEnvTests.xctest/Contents/MacOS/SwiftTestingEnvTests"

swift --version > "$out/toolchain.txt" 2>&1
sw_vers >> "$out/toolchain.txt" 2>/dev/null

json_escaped() { printf '%s' "$1" | sed 's#/#\\\\/#g'; } # a path as JSON spells it, as a sed pattern

# xctest prints its whole environment when it rejects an argument; that dump holds the account's
# PATH (and MANPATH, CPATH, ...), which lists what is installed under the home directory. Only the
# variables revid sets are kept; the dump's other lines read <environment line removed>.
strip_environment_dump() { # file, in place
    /usr/bin/awk '
        /^Environment: \{$/ { inside = 1; print; next }
        inside && /^\}$/ { inside = 0; print; next }
        inside {
            if ($0 ~ /^ *"?(HOME|CFFIXED_USER_HOME|TMPDIR|LC_ALL|TZ|SWIFT_DETERMINISTIC_HASHING)"? = /) print
            else print "    <environment line removed>"
            next
        }
        { print }
    ' "$1" > "$1.env" && mv "$1.env" "$1"
}

scrub() { # file: replaces personal and run-specific paths in place, raw and JSON-escaped
    strip_environment_dump "$1"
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

collect() { # case: moves the reports the processes wrote into the captures, numbered by time
    n=0
    for file in $(ls -tr "$reports"/*.json 2>/dev/null); do
        n=$((n + 1))
        framework=$(basename "$file" | sed 's/-[0-9]*\.json$//')
        target="$out/$1.$framework.json"
        [ -e "$target" ] && target="$out/$1.$framework.$n.json"
        mv "$file" "$target"
        scrub "$target"
    done
    echo "$1: $n report(s)"
}

run_case() { # case, environment (direct | revid), then the command
    name=$1; mode=$2; shift 2
    dir="$work/cases/$name"
    mkdir -p "$dir"
    rm -rf "$reports"
    echo "$name start: $(uptime)" >> "$log"
    if [ "$mode" = revid ]; then
        revid_env "$dir" "$@" > "$out/$name.console.txt" 2>&1
    else
        env "$@" > "$out/$name.console.txt" 2>&1
    fi
    status=$?
    echo "$name end: $(uptime)" >> "$log"
    echo "$name: exit $status" | tee -a "$log"
    echo "exit $status" >> "$out/$name.console.txt"
    scrub "$out/$name.console.txt"
    collect "$name"
}

swift_testing="swift test --skip-build --build-system swiftbuild --disable-xctest"
xctest="swift test --skip-build --build-system swiftbuild --parallel --disable-swift-testing"

# 1. Directly, then under revid's environment, on both channels as revid invokes them.
# shellcheck disable=SC2086
run_case direct-swift-testing direct $swift_testing
run_case direct-xctest direct $xctest --xunit-output "$work/cases/direct-xctest.xml"
run_case revid-env-swift-testing revid $swift_testing
run_case revid-env-xctest revid $xctest --xunit-output "$work/cases/revid-env-xctest.xml"

# 2. AppleLocale in the redirected home's global preferences (§12.6's "per-arm home" mechanism).
mkdir -p "$work/cases/revid-env-home-globaldefaults/home/Library/Preferences"
plist="$work/cases/revid-env-home-globaldefaults/home/Library/Preferences/.GlobalPreferences.plist"
plutil -create xml1 "$plist" && plutil -insert AppleLocale -string en_US_POSIX "$plist"
run_case revid-env-home-globaldefaults revid $swift_testing

# 3. Launch-argument routes to AppleLocale under revid's environment. SwiftPM runs Swift Testing
# through swiftpm-testing-helper with DYLD_FRAMEWORK_PATH / DYLD_LIBRARY_PATH set; the direct
# routes set the same two variables.
dyld_framework="DYLD_FRAMEWORK_PATH=$platform/Library/Frameworks:$platform/Library/PrivateFrameworks"
dyld_library="DYLD_LIBRARY_PATH=$products:$platform/usr/lib"
run_case route-swift-test-passthrough revid $swift_testing -- -AppleLocale en_US_POSIX
run_case route-helper-appended revid "$dyld_framework" "$dyld_library" "$helper" --test-bundle-path "$st_binary" \
    --event-stream-version 6.4 --event-stream-output-path "$work/cases/route-helper-appended.jsonl" \
    "$st_binary" --testing-library swift-testing -AppleLocale en_US_POSIX
run_case route-helper-leading revid "$dyld_framework" "$dyld_library" "$helper" -AppleLocale en_US_POSIX \
    --test-bundle-path "$st_binary" "$st_binary" --testing-library swift-testing
run_case route-xctest-all-swift-testing-bundle revid xcrun xctest -XCTest All -AppleLocale en_US_POSIX \
    "$products/SwiftTestingEnvTests.xctest"
run_case route-xctest-selected-xctest-bundle revid xcrun xctest \
    -XCTest XCTestEnvTests.XCTestEnvProbes/testReportEnvironment -AppleLocale en_US_POSIX \
    "$products/XCTestEnvTests.xctest"
run_case route-xctest-no-selector revid xcrun xctest -AppleLocale en_US_POSIX "$products/XCTestEnvTests.xctest"
{
    for name in route-swift-test-passthrough route-helper-appended route-helper-leading \
        route-xctest-all-swift-testing-bundle route-xctest-selected-xctest-bundle route-xctest-no-selector \
        revid-env-home-globaldefaults; do
        status=$(tail -n 1 "$out/$name.console.txt")
        first=$(grep -m 1 -E 'error|Failure|Usage' "$out/$name.console.txt" | cut -c1-160)
        locale=$(for file in "$out/$name".*.json; do
            [ -f "$file" ] && /usr/bin/python3 -I -c 'import json, sys
r = json.load(open(sys.argv[1]))
print("%s: Locale.current %s, argument domain %s" % (r["framework"], r["locale"]["current"],
      r["locale"]["appleLocaleInArgumentDomain"]))' "$file"
        done)
        echo "$name: $status; ${locale:-no test ran}${first:+; first error line: $first}"
    done
} > "$out/routes.txt"

# 4. Through the real `revid pr` on a two-commit repository: the second commit modifies the Swift
# Testing test, so the hybrids run too. Every test process of every arm writes a report.
if [ -x "$revid" ]; then
    repo="$work/pr-repo"
    mkdir -p "$repo"
    cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$repo/"
    printf '.build/\n' > "$repo/.gitignore"
    (
        cd "$repo" || exit 1
        git init -q -b main
        git add -A && git -c user.name=probe -c user.email=probe@example.invalid commit -q -m base
        sed -i '' 's/#expect(report\["framework"\] as? String == "swift-testing")/#expect((report["framework"] as? String) == "swift-testing")/' \
            Tests/SwiftTestingEnvTests/EnvProbeTests.swift
        git add -A && git -c user.name=probe -c user.email=probe@example.invalid commit -q -m head
    )
    rm -rf "$reports"
    echo "revid-pr start: $(uptime)" >> "$log"
    (cd "$repo" && "$revid" pr --base HEAD~1 --head HEAD) > "$out/revid-pr.console.txt" 2>&1
    status=$?
    echo "revid-pr end: $(uptime)" >> "$log"
    echo "revid-pr: exit $status" | tee -a "$log"
    echo "exit $status" >> "$out/revid-pr.console.txt"
    scrub "$out/revid-pr.console.txt"
    collect revid-pr
else
    echo "revid-pr: skipped, no revid binary at $revid (set REVID_BIN)" | tee "$out/revid-pr.console.txt"
fi

# 5. What revid's fingerprint reads (SwiftToolchain.appleLocale: `defaults read -g AppleLocale`).
{
    printf 'direct: '; defaults read -g AppleLocale 2>&1
    printf 'revid environment: '; revid_env "$work/cases/defaults" defaults read -g AppleLocale 2>&1
    printf 'revid environment, AppleLocale in the redirected home: '
    revid_env "$work/cases/revid-env-home-globaldefaults" defaults read -g AppleLocale 2>&1
    # SwiftArmRunner.fingerprint() points HOME at <arm>/probe/home, which nothing creates.
    printf 'revid environment, home directory not created (as the fingerprint reads it): '
    missing="$work/cases/fingerprint/probe/home"
    env -i PATH="${PATH:-/usr/bin:/bin:/usr/sbin:/sbin}" HOME="$missing" CFFIXED_USER_HOME="$missing" \
        TMPDIR="$work/cases/fingerprint/probe/tmp/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=en_US_POSIX \
        defaults read -g AppleLocale 2>&1 || echo "nothing (exit $?)"
    printf 'revid pr header: '; grep -m 1 'locale:' "$out/revid-pr.console.txt" | sed 's/^ *//'
} > "$out/defaults.txt"
scrub "$out/defaults.txt"

/usr/bin/python3 -I "$here/summarize.py" "$out" > "$out/summary.txt"
# A home path left in a search-path list (PATH, MANPATH, ...) says what is installed there.
leak='/Users/|'"$(id -un)"'|<home>/[^":]*:|:<home>/'
if grep -rlE "$leak" "$out" >/dev/null; then
    echo "unscrubbed home path, account name or home-based search path in the captures:" >&2
    grep -rlE "$leak" "$out" >&2
    exit 1
fi
