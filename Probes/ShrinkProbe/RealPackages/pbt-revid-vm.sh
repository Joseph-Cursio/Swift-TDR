#!/bin/bash
# pbt-revid-vm.sh <revid commit> <list> [cap seconds]: pbt-vm.sh's step 4 alone, for the mutants whose revid run
# reached pbt-vm.sh's 3,600 s cap (#18). In the Tart VM revid-corpus only (run with Probes/EnvProbe/Keychain/vm.sh):
# testing the packages runs third-party code. <stage>/in holds this script, mutate.py, props.py (which mutate.py
# imports), the list and revid.bundle.
#
# The list: one mutant per line, tab-separated: repository, package directory, sha, mutant name, file (in the
# package), line, operator (mutate.py's). Each becomes the same two-commit repository as in pbt-vm.sh (base: the
# sha with the mutant; head: the sha) through `revid pr --format json --config docs/corpus/revid.yml
# --keep-workspaces`, capped at [cap seconds] (default 14,400). Results in out/<slug>/: revid.json, revid.stderr,
# revid-streams/<arm>/runs/<n>/{events.jsonl,console.txt} and wall.txt. A run stopped at the cap is copied before
# the SIGTERM (revid removes its run directory when stopped), so its streams are kept.
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
export GIT_TERMINAL_PROMPT=0 GIT_AUTHOR_NAME=probe GIT_AUTHOR_EMAIL=probe@example.invalid \
    GIT_COMMITTER_NAME=probe GIT_COMMITTER_EMAIL=probe@example.invalid
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1; list=$2; cap=${3:-14400}
work="$HOME/revid"
pkgs="$work/pbt"
arms="${TMPDIR%/}/revid-arms"
py=/usr/bin/python3

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
git_() { git -c core.hooksPath=/dev/null -c advice.detachedHead=false "$@"; }
# streams RUNDIR O: copies every arm run's events.jsonl and console.txt under RUNDIR to O/revid-streams.
streams() {
    local d arm n f
    for d in "$1"/R*/runs/*; do
        [[ -d $d ]] || continue
        arm=$(basename "$(dirname "$(dirname "$d")")"); n=$(basename "$d")
        mkdir -p "$2/revid-streams/$arm/runs/$n"
        for f in events.jsonl console.txt; do [[ -f $d/$f ]] && cp "$d/$f" "$2/revid-streams/$arm/runs/$n/"; done
    done
}

cd "$work/Swift-TDR" || exit 1
git_ fetch -q "$in/revid.bundle" HEAD && git_ checkout -q -f --detach "$head" || exit 1
swift build -c release --product revid > "$out/revid-build.log" 2>&1 \
    || { echo "error: the release build failed" >&2; tail -20 "$out/revid-build.log"; exit 1; }
revid="$work/Swift-TDR/.build/release/revid"
config="$work/Swift-TDR/docs/corpus/revid.yml"
"$revid" clean > /dev/null 2>&1
{
    echo "revid_commit $head"
    echo "list $list cap $cap"
    echo "revid_binary_sha256 $(shasum -a 256 "$revid" | cut -d' ' -f1)"
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/meta.txt"
mkdir -p "$pkgs" "$arms"

while IFS=$'\t' read -r repo pkgdir sha mutant file line op <&3; do
    [[ -z $repo || $repo == \#* ]] && continue
    slug=${repo//\//-}
    o="$out/$slug"; mkdir -p "$o"
    rr="$pkgs/$slug-revid"; rm -rf "$rr"; mkdir -p "$rr"
    echo "== $repo $mutant ($file:$line $op) $(date -u +%H:%M:%S)"
    [[ $pkgdir == . ]] && rel=$file || rel="$pkgdir/$file"
    if ! { git_ -C "$rr" init -q -b main && git_ -C "$rr" fetch -q --depth 1 "https://github.com/$repo.git" "$sha" \
            && git_ -C "$rr" checkout -q --detach FETCH_HEAD && rm -rf "$rr/.git"; } > "$o/fetch.log" 2>&1; then
        echo "  fetch failed"; continue
    fi
    cp "$rr/$rel" "$pkgs/original.swift"
    ( cd "$rr" && git_ init -q -b main && $py -I "$in/mutate.py" apply "$rr/$pkgdir" "$file" "$line" "$op" > "$o/mutant.txt" \
        && git_ add -A && GIT_AUTHOR_DATE=2025-01-01T12:00:00Z GIT_COMMITTER_DATE=2025-01-01T12:00:00Z git_ commit -q -m "base: mutant $mutant" \
        && cp "$pkgs/original.swift" "$rr/$rel" && git_ add -A \
        && GIT_AUTHOR_DATE=2025-01-01T12:01:00Z GIT_COMMITTER_DATE=2025-01-01T12:01:00Z git_ commit -q -m "head: the sha" ) \
        || { echo "  mutant commits failed"; continue; }
    before=$(ls "$arms")
    ( cd "$rr" && exec "$revid" pr --package-path "$rr/$pkgdir" --base HEAD~1 --head HEAD --format json \
        --config "$config" --keep-workspaces ) > "$o/revid.json" 2> "$o/revid.stderr" &
    pid=$!; waited=0; t0=$(now); stopped=0
    while kill -0 "$pid" 2>/dev/null; do
        sleep 5; waited=$((waited + 5))
        if (( waited == cap )); then
            stopped=1
            r=$(comm -13 <(echo "$before" | sort) <(ls "$arms" | sort) | head -1)
            [[ -n $r ]] && streams "$arms/$r" "$o"
            kill -TERM $(tree "$pid") 2>/dev/null
        elif (( waited == cap + 15 )); then kill -KILL $(tree "$pid") 2>/dev/null; fi
    done
    wait "$pid"; rrc=$?
    echo "exit $rrc stopped $stopped wall $(since "$t0")" > "$o/wall.txt"
    echo "  revid: $(cat "$o/wall.txt")"
    r=$(comm -13 <(echo "$before" | sort) <(ls "$arms" | sort) | head -1)
    if [[ -n $r ]]; then streams "$arms/$r" "$o"; rm -rf "${arms:?}/$r"; fi
    rm -rf "$rr"
done 3< "$in/$list"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
echo "left: $(ls "$arms" | wc -l | tr -d ' ') run directories"
