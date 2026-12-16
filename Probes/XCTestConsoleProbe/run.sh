#!/bin/sh
# SW-26, SW-3: captures `swift test --parallel` XCTest output and xUnit into Captures/swift-<version>[-linux]/.
# The package is copied to a fixed directory first, so the captures name no developer's home and the
# reading tests have one package root. Every run fails by design.
set -u

here=$(cd "$(dirname "$0")" && pwd)
work=${XCTEST_PROBE_WORK:-/private/tmp/revid-xctest-probe}
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"
[ "$(uname -s)" = Linux ] && out="$out-linux"

rm -rf "${work:?}"
mkdir -p "$work" "$out"
cp -R "$here/Package.swift" "$here/Sources" "$here/Tests" "$work/"
cd "$work" || exit 1
swift build --build-tests >/dev/null 2>&1 || { echo "build failed" >&2; exit 1; }
swift --version > "$out/toolchain.txt" 2>&1

rm -f "$out/xctest.xml"
swift test --skip-build --parallel --disable-swift-testing --xunit-output "$out/xctest.xml" > "$out/xctest.console.txt" 2>&1
echo "xctest: exit $?"
sed -E 's#/(private/)?var/folders/[^ /]+/[^ /]+/T/#$TMPDIR/#g' "$out/xctest.console.txt" > "$out/xctest.tmp" \
    && mv "$out/xctest.tmp" "$out/xctest.console.txt"
