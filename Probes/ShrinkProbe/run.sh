#!/bin/sh
# M0 probe run (§16 M0, SW-20): how long a failing swift-property-based 2.0.1 property takes to
# shrink, by input shape, against revid's default 120 s watchdog. Runs every property test alone,
# serially, n times (seeds cannot be pinned from outside the source, §12.6, so each run draws
# afresh), as revid runs a Swift Testing selection: debug build, --build-system swiftbuild,
# --disable-xctest and the 6.4 event stream. Writes Captures/swift-<version>/runs.tsv (one row per
# run: counts, timings, load averages) and summary.txt (per test: n, median, p90 by nearest rank).
# Raw consoles and event streams stay in $work/raw, out of the repository.
#
#   ./run.sh                          the fast tests (SHRINK_PROBE_FAST_RUNS each, default 10), then
#                                     the slow ones (SHRINK_PROBE_SLOW_RUNS each, default 5)
#   SHRINK_PROBE_TESTS="intWide nestedArraysSlow" ./run.sh   only these, SHRINK_PROBE_RUNS each
#
# A run still going after SHRINK_PROBE_CAP seconds (default 600) is stopped and recorded as capped.
# Every `swift test` here fails by design. The machine's load is recorded, not controlled.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${SHRINK_PROBE_WORK:-${TMPDIR:-/tmp}/revid-shrink-probe}
cap=${SHRINK_PROBE_CAP:-600}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"

rm -rf "$work/Tests"
mkdir -p "$work" "$out"
cp -R "$here/Package.swift" "$here/Package.resolved" "$here/Tests" "$work/"
cd "$work" || exit 1
swift build --build-tests --build-system swiftbuild >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }

swift --version > "$out/toolchain.txt" 2>&1
sw_vers >> "$out/toolchain.txt" 2>/dev/null
sysctl -n machdep.cpu.brand_string hw.ncpu >> "$out/toolchain.txt" 2>/dev/null

measure() { # runs, cap, then test names
    /usr/bin/python3 -I "$here/measure.py" "$work" "$out" "$@"
}

if [ -n "${SHRINK_PROBE_TESTS:-}" ]; then
    # shellcheck disable=SC2086
    measure "${SHRINK_PROBE_RUNS:-5}" "$cap" $SHRINK_PROBE_TESTS
else
    measure "${SHRINK_PROBE_FAST_RUNS:-10}" "$cap" \
        intWide intRare stringLength intArraySum structArray structArrayLarge nestedArrays
    measure "${SHRINK_PROBE_SLOW_RUNS:-5}" "$cap" \
        intWideSlow stringLengthSlow intArraySumSlow nestedArraysSlow structArraySlow
fi
