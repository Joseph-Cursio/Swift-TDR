#!/bin/bash
# Either guest: builds revid from revid.bundle and clones the packages of prs.tsv.
# Arguments: the input directory, the work directory.
set -euo pipefail
in=$1; work=$2
git config --global advice.detachedHead false
mkdir -p "$work/repos" "$work/out"; cd "$work"
[ -d Swift-TDR ] || git clone -q "$in/revid.bundle" Swift-TDR
(cd Swift-TDR && git fetch -q "$in/revid.bundle" HEAD && git checkout -q --detach FETCH_HEAD \
    && git rev-parse HEAD && swift build -c release --product revid 2>&1 | tail -1)
cut -f1 "$in/prs.tsv" | sort -u | while read -r repo; do
    [ -d "repos/${repo#*/}" ] || git clone -q "https://github.com/$repo.git" "repos/${repo#*/}"
done
