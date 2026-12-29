#!/bin/bash
# The timed job of vm-cost.sh: `revid pr` at tier 2 on the planted fixture m3-intended-change, whose test edit makes both
# hybrid arms run. Trusted code, no dependency, no network. Usage: job.sh <share> ; prints the finding rows and "job ok".
set -euo pipefail
share=$1
work=$(mktemp -d "${TMPDIR:-/tmp}/revid-iso-job.XXXXXX")
trap 'rm -rf "${work:?}"' EXIT
cp -R "$share/fixture/base" "$work/repo"; cd "$work/repo"
git init -q .; git config user.name probe; git config user.email probe@example.invalid
git add -A; git commit -q -m base; base=$(git rev-parse HEAD)
cp -R "$share/fixture/planted/head/." .; git add -A; git commit -q -m head
"$share/revid" pr --base "$base" --head HEAD > "$work/report.txt" 2> "$work/error.txt" || { cat "$work/error.txt"; exit 1; }
grep -E 'M3' "$work/report.txt"
echo "job ok"
