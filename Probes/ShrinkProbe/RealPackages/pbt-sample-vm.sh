#!/bin/bash
# pbt-sample-vm.sh <list> [runs] [wait seconds]: where a property run alone on a mutant spends a long silence
# (#18). In the Tart VM revid-corpus only (run with Probes/EnvProbe/Keychain/vm.sh): building and testing the
# packages runs third-party code. <stage>/in holds this script, mutate.py, props.py and the list.
#
# The list is pbt-repeat-vm.sh's: repository, package directory, sha, mutant, file, line, operator, names.
# Per mutant: fetch the sha, apply the mutant, build the tests (debug, swiftbuild, as the package declares
# its dependencies, so shrinking as it is). Then each name runs alone up to [runs] times (default 8),
# `--filter '[./]<name>\('`. A run still going after [wait seconds] one-second polls (default 60) is
# sampled: every process under `swift test` for 5 s with macOS's `sample` (call stacks in PropertyBased's
# shrink loop, or in its trial loop over the code under test), then the run is stopped. The script does
# not check that the run is silent: read the live stream it keeps (<n>.jsonl) for that. A name stops after
# 2 sampled runs. Results in out/<slug>/: <mutant>.<name>.<n>.{log,jsonl},
# <mutant>.<name>.<n>.sample.<pid>.txt and runs.tsv (mutant, name, run, wall seconds, exit code, sampled).
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
export GIT_TERMINAL_PROMPT=0
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; list=$1; runs=${2:-8}; wait_s=${3:-60}
pkgs="$HOME/revid/pbt"
py=/usr/bin/python3
st=(--build-system swiftbuild)

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
git_() { git -c core.hooksPath=/dev/null -c advice.detachedHead=false "$@"; }

{
    echo "list $list runs $runs wait $wait_s"
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/meta.txt"
mkdir -p "$pkgs"

while IFS=$'\t' read -r repo pkgdir sha mutant file line op names <&3; do
    [[ -z $repo || $repo == \#* ]] && continue
    slug=${repo//\//-}
    o="$out/$slug"; mkdir -p "$o"
    dir="$pkgs/$slug-sample"; pkg="$dir/$pkgdir"
    echo "== $repo $mutant ($file:$line $op): $names $(date -u +%H:%M:%S)"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! { git_ -C "$dir" init -q && git_ -C "$dir" fetch -q --depth 1 "https://github.com/$repo.git" "$sha" \
            && git_ -C "$dir" checkout -q --detach FETCH_HEAD; } > "$o/fetch.log" 2>&1; then
        echo "  fetch failed"; continue
    fi
    $py -I "$in/mutate.py" apply "$pkg" "$file" "$line" "$op" > "$o/$mutant.mutant.txt" || { echo "  mutant failed"; continue; }
    [[ -s $o/runs.tsv ]] || printf '# mutant\tname\trun\twall_s\trc\tsampled\n' > "$o/runs.tsv"
    t0=$(now)
    swift build --package-path "$pkg" "${st[@]}" --build-tests > "$o/$mutant.build.log" 2>&1; rc=$?
    echo "  build: rc $rc in $(since "$t0") s"
    (( rc == 0 )) || continue
    for name in ${names//,/ }; do
        sampled_runs=0
        for ((n = 1; n <= runs && sampled_runs < 2; n++)); do
            base="$o/$mutant.$name.$n"; t="$pkgs/tmp-sample"
            rm -rf "$t"; mkdir -p "$t"; rm -f "$base.jsonl"
            t0=$(now)
            env TMPDIR="$t/" swift test --package-path "$pkg" "${st[@]}" --skip-build --disable-xctest \
                --filter "[./]$name\\(" --event-stream-output-path "$base.jsonl" --event-stream-version 6.4 \
                < /dev/null > "$base.log" 2>&1 &
            pid=$!; waited=0; sampled=0
            while kill -0 "$pid" 2>/dev/null; do
                sleep 1; waited=$((waited + 1))
                if (( waited == wait_s )); then
                    for p in $(tree "$pid"); do
                        [[ $p == "$pid" ]] && continue
                        { echo "# pid $p: $(ps -o command= -p "$p" 2>/dev/null)"
                          sample "$p" 5 2>&1; } > "$base.sample.$p.txt"
                    done
                    sampled=1
                    cat "$t"/swiftpm-test-output-*/event-stream-*.jsonl > "$base.jsonl" 2>/dev/null
                    kill -TERM $(tree "$pid") 2>/dev/null
                elif (( waited == wait_s + 30 )); then
                    kill -KILL $(tree "$pid") 2>/dev/null
                fi
            done
            wait "$pid"; rc=$?
            (( sampled )) && sampled_runs=$((sampled_runs + 1))
            printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$mutant" "$name" "$n" "$(since "$t0")" "$rc" "$sampled" >> "$o/runs.tsv"
            echo "    $name #$n: rc $rc, sampled $sampled"
            rm -rf "$t"
        done
    done
    rm -rf "$dir"
done 3< "$in/$list"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
