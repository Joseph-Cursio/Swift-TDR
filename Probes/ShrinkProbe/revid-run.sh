#!/bin/sh
# SW-20 through revid itself: a two-commit package (RevidRun/base, then RevidRun/head on top) where
# the base's Basket.parcels never splits and the head fixes it and adds two property tests of the
# probe's slow shapes (structArraySlow, nestedArraysSlow). Each new test passes on head code (R11)
# and fails on base code (R01), where it shrinks; the question is whether R01 reads FAIL or TIMEOUT
# under revid's default 120 s watchdog. Commits use a fixed author and date, so the SHAs are the
# same on every run.
#
#   ./revid-run.sh [label] [extra revid pr arguments...]
#
# REVID_BIN (default: the root package's release build) is the binary. The JSON report, stderr,
# wall time and load averages go to $work/<label>.*; Captures/swift-<version>/revid-<label>.txt gets
# the rows' cells, the arm notes and the timing block (summarize-revid.py).
set -u

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=${SHRINK_PROBE_REVID_WORK:-${TMPDIR:-/tmp}/revid-shrink-revid}
revid=${REVID_BIN:-$root/.build/release/revid}
label=${1:-run}
[ $# -gt 0 ] && shift
toolchain=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$toolchain"
repo="$work/repo"

mkdir -p "$work" "$out"
if [ ! -d "$repo/.git" ]; then
    mkdir -p "$repo"
    cp -R "$here/RevidRun/base/." "$repo/"
    cd "$repo" || exit 1
    export GIT_AUTHOR_NAME=probe GIT_AUTHOR_EMAIL=probe@example.invalid GIT_COMMITTER_NAME=probe \
        GIT_COMMITTER_EMAIL=probe@example.invalid GIT_AUTHOR_DATE=2025-01-01T12:00:00Z \
        GIT_COMMITTER_DATE=2025-01-01T12:00:00Z
    git init -q -b main && git add -A && git commit -q -m base
    cp -R "$here/RevidRun/head/." "$repo/"
    git add -A && git commit -q -m "Fix Basket.parcels; add parcel properties"
fi
cd "$repo" || exit 1
base=$(git rev-parse HEAD~1)
head=$(git rev-parse HEAD)

# Which revid ran: the repository's commit and the binary (relative to the repository when inside it,
# so no home path reaches the capture). A dirty tree is flagged.
revid_commit=$(git -C "$root" rev-parse --short HEAD 2>/dev/null || echo unknown)
git -C "$root" diff --quiet HEAD -- Sources Package.swift Package.resolved 2>/dev/null || revid_commit="$revid_commit+dirty"
case "$revid" in "$root"/*) revid_shown=${revid#"$root"/} ;; *) revid_shown=$(basename "$revid") ;; esac
{ echo "label=$label base=$base head=$head args=$*"; echo "revid=$revid_shown commit=$revid_commit"
  echo "before: $(uptime)"; } > "$work/$label.meta"
start=$(date +%s)
"$revid" pr --package-path "$repo" --base "$base" --head "$head" --format json "$@" \
    > "$work/$label.json" 2> "$work/$label.stderr"
status=$?
end=$(date +%s)
{ echo "after: $(uptime)"; echo "exit=$status wall_s=$((end - start))"; } >> "$work/$label.meta"
cat "$work/$label.meta"
/usr/bin/python3 -I "$here/summarize-revid.py" "$work/$label.json" "$work/$label.meta" > "$out/revid-$label.txt"
cat "$out/revid-$label.txt"
