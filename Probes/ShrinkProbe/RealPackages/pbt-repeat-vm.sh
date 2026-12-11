#!/bin/bash
# pbt-repeat-vm.sh <list> [repeats] [cap seconds]: red properties that a crash cut short in pbt-vm.sh's runs, run
# alone again, with the library's shrinking on and then off (#18). In the Tart VM revid-corpus only (run with
# Probes/EnvProbe/Keychain/vm.sh): building and testing the packages runs third-party code. <stage>/in holds this
# script, mutate.py, props.py and the list.
#
# The list: one mutant per line, tab-separated: repository, package directory, sha, mutant name, file (in the
# package), line, operator (mutate.py's), and the property names to run, comma-separated. Per mutant: fetch the
# sha, apply the mutant, build the tests (debug, swiftbuild); then for shrinking `on` (as the package declares
# it) and `off` (the swift-property-based dependency given `traits: []`, so the `EnableShrinking` default trait
# is off; a test or suite that adds `.shrinking` keeps it; `.build` is removed first, since an incremental
# swiftbuild build kept its on-disk description and did not recompile PropertyBased), each name runs alone
# [repeats] times (default 3),
# `--filter '[./]<name>\('`, capped at [cap seconds] (default 600), each run with its own TMPDIR so a stopped
# run's live streams (E110) are kept. Results in out/<slug>/: <mutant>.<on|off>.<name>.<n>.{jsonl,log} and
# runs.tsv (mutant, shrinking, name, repeat, wall seconds, exit code, stopped, stream source, sentinel); reds.py's
# stream() reads the per-test status, seconds and shrink steps on the host. Each mode first runs a sentinel,
# `zzShrinkSentinel`, written at the root of the first name's test target: a property that always fails on its own
# input. Its stream says whether the mode's build shrinks ("shrunk down from"), so the label is checked, not
# assumed; a mode whose sentinel disagrees with it is reported and its names are not run. `traits: []` only
# works when no other package in the graph declares swift-property-based with its default traits: Grafluent's
# SwiftPRNG does, and Grafluent's off sentinel still shrank.
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
export GIT_TERMINAL_PROMPT=0
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; list=$1; reps=${2:-3}; cap=${3:-600}
pkgs="$HOME/revid/pbt"
py=/usr/bin/python3
st=(--build-system swiftbuild)

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
git_() { git -c core.hooksPath=/dev/null -c advice.detachedHead=false "$@"; }
# capped SECONDS LOG CMD...: as in pbt-vm.sh (rc, took, stopped; LIVE_DIR's streams to LIVE_SNAP before the stop).
capped() {
    local cap=$1 log=$2 t0 pid waited=0
    shift 2
    t0=$(now); stopped=0
    "$@" < /dev/null > "$log" 2>&1 &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        sleep 1; waited=$((waited + 1))
        if (( waited == cap )); then
            stopped=1
            [[ -n ${LIVE_DIR:-} ]] && cat "$LIVE_DIR"/swiftpm-test-output-*/event-stream-*.jsonl > "$LIVE_SNAP" 2>/dev/null
            echo "stopped after $cap s" >> "$log"; kill -TERM $(tree "$pid") 2>/dev/null
        elif (( waited == cap + 15 )); then
            kill -KILL $(tree "$pid") 2>/dev/null
        fi
    done
    wait "$pid"; rc=$?
    took=$(since "$t0")
}
# test_ PKG LOG EVENTS FILTER CAP: as in pbt-vm.sh (src: channel, live or none).
test_() {
    local t="$pkgs/tmp-test"
    rm -f "$3" "$3.live"; rm -rf "$t"; mkdir -p "$t"
    LIVE_DIR=$t LIVE_SNAP=$3.live capped "$5" "$2" env TMPDIR="$t/" swift test --package-path "$1" "${st[@]}" \
        --skip-build --disable-xctest --filter "$4" --event-stream-output-path "$3" --event-stream-version 6.4
    if [[ -s $3 ]]; then src=channel
    elif [[ -s $3.live ]]; then mv "$3.live" "$3"; src=live
    elif cat "$t"/swiftpm-test-output-*/event-stream-*.jsonl > "$3" 2>/dev/null && [[ -s $3 ]]; then src=live
    else src=none; fi
    rm -f "$3.live"; rm -rf "$t"
}

{
    echo "list $list repeats $reps cap $cap"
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
    dir="$pkgs/$slug-repeat"; pkg="$dir/$pkgdir"
    echo "== $repo $mutant ($file:$line $op): $names $(date -u +%H:%M:%S)"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! { git_ -C "$dir" init -q && git_ -C "$dir" fetch -q --depth 1 "https://github.com/$repo.git" "$sha" \
            && git_ -C "$dir" checkout -q --detach FETCH_HEAD; } > "$o/fetch.log" 2>&1; then
        echo "  fetch failed"; continue
    fi
    $py -I "$in/mutate.py" apply "$pkg" "$file" "$line" "$op" > "$o/$mutant.mutant.txt" || { echo "  mutant failed"; continue; }
    [[ -s $o/runs.tsv ]] || printf '# mutant\tshrinking\tname\trepeat\twall_s\trc\tstopped\tstream\tsentinel\n' > "$o/runs.tsv"
    first=${names%%,*}
    home=$(grep -rl --include='*.swift' "func $first(" "$pkg/Tests" 2>/dev/null | head -1)
    [[ -n $home ]] || { echo "  no test file declares $first"; continue; }
    rel=${home#"$pkg"/Tests/}; target="$pkg/Tests/${rel%%/*}"  # the test target's root (subdirectories may be excluded)
    cat > "$target/ZZShrinkSentinel.swift" <<'SWIFT'
import PropertyBased
import Testing

// pbt-repeat-vm.sh's sentinel: fails on almost every input, so the failure report says whether it shrank.
@Test func zzShrinkSentinel() async {
    await propertyCheck(count: 100, input: Gen.int(in: 0 ... 1_000_000)) { n in
        #expect(n < 1_000)
    }
}
SWIFT
    echo "  sentinel in ${target#"$pkg"/}"
    for mode in on off; do
        if [[ $mode == off ]]; then
            rm -rf "$pkg/.build"
            # The dependency's declaration, one line in every package here: add `traits: []` before its closing ")".
            perl -0pi -e 's{(\.package\(url:\s*"https://github\.com/x-sheep/swift-property-based(?:\.git)?",[^)\n]*?)\)}{$1, traits: [])}' \
                "$pkg/Package.swift"
            grep -n "swift-property-based" "$pkg/Package.swift" > "$o/$mutant.off.manifest.txt"
            grep -q 'traits: \[\]' "$o/$mutant.off.manifest.txt" || { echo "  could not turn shrinking off"; break; }
        fi
        capped 2400 "$o/$mutant.$mode.build.log" swift build --package-path "$pkg" "${st[@]}" --build-tests
        echo "  build ($mode): rc $rc in $took s"
        (( rc == 0 )) || { echo "  build failed"; break; }
        test_ "$pkg" "$o/$mutant.$mode.sentinel.log" "$o/$mutant.$mode.sentinel.jsonl" "zzShrinkSentinel" 300
        if grep -q 'shrunk down from' "$o/$mutant.$mode.sentinel.jsonl" 2>/dev/null; then sentinel=shrinks
        elif grep -q 'Failure occured with input' "$o/$mutant.$mode.sentinel.jsonl" 2>/dev/null; then sentinel=no-shrink
        else sentinel=unknown; fi
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$mutant" "$mode" zzShrinkSentinel 1 "$took" "$rc" "$stopped" "$src" "$sentinel" >> "$o/runs.tsv"
        echo "  sentinel ($mode): $sentinel"
        if [[ $mode == on && $sentinel != shrinks ]] || [[ $mode == off && $sentinel != no-shrink ]]; then
            echo "  shrinking is not $mode in this build; its names are not run"; continue
        fi
        for name in ${names//,/ }; do
            for ((n = 1; n <= reps; n++)); do
                test_ "$pkg" "$o/$mutant.$mode.$name.$n.log" "$o/$mutant.$mode.$name.$n.jsonl" "[./]$name\\(" "$cap"
                printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$mutant" "$mode" "$name" "$n" "$took" "$rc" "$stopped" "$src" "$sentinel" >> "$o/runs.tsv"
                echo "    $mode $name #$n: rc $rc, $took s, stopped $stopped, stream $src"
            done
        done
    done
    rm -rf "$dir"
done 3< "$in/$list"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
