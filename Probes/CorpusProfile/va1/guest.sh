#!/bin/bash
# In the container, as the unprivileged user (run.sh): `revid pr` at Tier 2 on each named PR of the sample, one at a
# time. This builds and runs third-party code. With MODE=classify it runs `revid classify` instead, which reads the two
# commits and builds nothing.
# Writes out/<label>.json (the report), out/<label>.err and a line to out/log.tsv: label, exit status, seconds.
set -uo pipefail
cd "$HOME" || exit 1
export GIT_TERMINAL_PROMPT=0 TMPDIR=/tmp LANG=C.UTF-8
limit=${LIMIT:-3600}
mkdir -p out
if [ ! -d Swift-TDR ]; then git clone -q /in/revid.bundle Swift-TDR || exit 1; fi
revid=$HOME/Swift-TDR/.build/release/revid
if [ ! -x "$revid" ]; then
    (cd Swift-TDR && swift build -c release --product revid -j 4 > ../out/revid-build.log 2>&1) || { tail -20 out/revid-build.log; exit 1; }
fi
"$revid" rules | cmp -s - Swift-TDR/docs/rules.md || { echo "revid rules differ from docs/rules.md"; exit 1; }
{
    echo "revid_commit $(git -C Swift-TDR rev-parse HEAD)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "os $(. /etc/os-release; echo "$PRETTY_NAME") $(uname -srm)"
    echo "cpus $(nproc) memory $(awk '/^MemTotal/ {print $2, $3}' /proc/meminfo)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} >> out/meta.txt
for label in "$@"; do
    IFS=$'\t' read -r _ id base head cutoff _ < <(awk -F'\t' -v l="$label" '$1 == l' /in/sample.tsv)
    [ -n "${id:-}" ] || { echo "no $label in the sample"; continue; }
    repo=$HOME/repo
    rm -rf "${repo:?}" /tmp/revid-arms
    if ! { git init -q "$repo" && git -C "$repo" fetch -q "https://github.com/${id%#*}" "$base" "$head" "refs/pull/${id#*#}/head" \
        && git -C "$repo" -c advice.detachedHead=false checkout -q --detach -f "$head"; } > "out/$label.err" 2>&1 < /dev/null; then
        printf '%s\tprepare-failed\t0\n' "$label" >> out/log.tsv; echo "$label prepare-failed"; continue
    fi
    start=$(date +%s); status=0
    if [ "${MODE:-pr}" = classify ]; then
        command=(classify --package-path "$repo" --base "$base" --head "$head" --format json)
    else
        command=(pr --package-path "$repo" --base "$base" --head "$head" --tier 2 --format json
            --resolution-cutoff "$cutoff" --config Swift-TDR/docs/corpus/revid.yml)
    fi
    timeout -k 30 "$limit" "$revid" "${command[@]}" > "out/$label.json" 2> "out/$label.err" < /dev/null || status=$?
    printf '%s\t%s\t%s\n' "$label" "$status" "$(($(date +%s) - start))" >> out/log.tsv
    echo "$label exit $status $(($(date +%s) - start))s, free $(df -h / | awk 'END {print $4}')"
    rm -rf "${repo:?}" /tmp/revid-arms
done
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> out/meta.txt
