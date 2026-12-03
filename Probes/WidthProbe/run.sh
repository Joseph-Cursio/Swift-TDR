#!/bin/sh
# M0 width probe (E101): how many Swift Testing tests are running when a test process dies (EX-9,
# SW-19). Builds the package in a scratch directory, runs it three times with TRAP=1 under the 6.4
# event stream, and writes Captures/swift-<version>/ev{1,2,3}.jsonl next to this script (the work
# directory reads <work>) and summary.md, count.py's table. Every `swift test` fails by design.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${WIDTH_PROBE_WORK:-/private/tmp/revid-width-probe}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out=${WIDTH_PROBE_OUT:-"$here/Captures/swift-$toolchain"}

rm -rf "$work"
mkdir -p "$work" "$out"
cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$work/"
cd "$work" || exit 1
swift build --build-tests >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }

for run in 1 2 3; do
    rm -f "$out/ev$run.jsonl"
    TRAP=1 swift test --skip-build --event-stream-version 6.4 \
        --event-stream-output-path "$work/ev$run.jsonl" > "$work/ev$run.console.txt" 2>&1
    echo "ev$run: exit $?"
    python3 -I -c 'import sys; root, src, dst = sys.argv[1:]; text = open(src).read()
open(dst, "w").write(text.replace(root.replace("/", "\\/"), "<work>").replace(root, "<work>"))' \
        "$work" "$work/ev$run.jsonl" "$out/ev$run.jsonl"
done
python3 -I "$here/count.py" "$out"/ev1.jsonl "$out"/ev2.jsonl "$out"/ev3.jsonl > "$out/summary.md"
cat "$out/summary.md"
