#!/bin/bash
# Guest only (vm.sh, round 2): how long #291's long tests really run. Argument: the revid commit (unused but
# passed by vm.sh). Writes to the out share:
#   slow-events.jsonl, slow-console.txt     debug: only the six tests revid's first round read TIMEOUT alone,
#                                           one `swift test` (a helper per target, in turn), no watchdog, capped at SLOW_CAP seconds
#   release-events.jsonl, release-console.txt  release (upstream CI's `swift test -c release`): every Swift
#                                           Testing test, capped at RELEASE_CAP seconds
#   cpu-slow.tsv                            guest.sh's 30 s samples during the debug run
#   timings2.tsv                            step, seconds, exit status, load before
# Event streams are written in the guest and copied out (round 1's stream on the share was never created).
set -uo pipefail
out="/Volumes/My Shared Files/out"
slow_cap=${SLOW_CAP:-10800} release_cap=${RELEASE_CAP:-3600}
clone="$HOME/revid/clones/816358583" head=147b847bbaa7da44cb14b76d80d20e698215124a

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
capped() {
    local cap=$1 log=$2; shift 2
    local marker="$log.capped"; rm -f "$marker"
    "$@" > "$log" 2>&1 &
    local pid=$!
    ( sleep "$cap"; victims=$(tree "$pid"); touch "$marker"; kill -TERM $victims; sleep 30; kill -KILL $victims $(tree "$pid") ) > /dev/null 2>&1 &
    local watchdog=$!
    wait "$pid"; local status=$? ended; ended=$(now)
    if [[ -e $marker ]]; then wait "$watchdog" 2>/dev/null; status=124; rm -f "$marker"
    else kill "$watchdog" 2>/dev/null; wait "$watchdog" 2>/dev/null; fi
    echo "$status $ended"
}
timed() {
    local step=$1 cap=$2 log=$3; shift 3
    local before t0 result
    before=$(load1); t0=$(now)
    result=$(capped "$cap" "$log" "$@")
    printf '%s\t%.3f\t%s\t%s\n' "$step" "$(echo "${result#* } - $t0" | bc)" "${result% *}" "$before" >> "$out/timings2.tsv"
}
settle() { local waited=0; while (( waited < 180 )) && awk -v l="$(load1)" 'BEGIN { exit !(l >= 3) }'; do sleep 10; waited=$((waited + 10)); done; }
sampler() {
    local t0; t0=$(now)
    while :; do
        local line; line="$(echo "$(now) - $t0" | bc)	$(load1)	"
        for pid in $(pgrep -f 'swiftpm-testing-helper|/xctest '); do
            line+="$pid:$(ps -o pcpu= -p "$pid" | tr -d ' '):$(($(ps -M -p "$pid" 2>/dev/null | wc -l) - 1)) "
        done
        echo "$line" >> "$1"
        sleep 30
    done
}

: > "$out/timings2.tsv"; : > "$out/cpu-slow.tsv"
pkg="$HOME/wd/pkg"; rm -rf "$HOME/wd"; mkdir -p "$pkg"
git -C "$clone" archive "$head" | tar -x -C "$pkg"
cd "$pkg"
swift package resolve > "$HOME/wd/resolve.log" 2>&1

slow='HeAPITests/bfvUInt32\(|HeAPITests/bfvUInt64\(|IndexPirTests/indexPir\(|KeywordPirTests/keywordPirMulPirLargeParameters\(|CiphertextMatrixTests/extractDenseRow\(|MatrixMultiplicationTests/matrixMulLargeDimensions\('
timed debug-build 3600 "$HOME/wd/debug-build.log" swift build --build-tests --build-system swiftbuild
settle
sampler "$out/cpu-slow.tsv" & sampler_pid=$!
timed slow-test "$slow_cap" "$out/slow-console.txt" swift test --skip-build --build-system swiftbuild --disable-xctest \
    --filter "$slow" --event-stream-output-path "$HOME/wd/slow-events.jsonl" --event-stream-version 6.4
kill "$sampler_pid" 2>/dev/null; wait "$sampler_pid" 2>/dev/null
cp "$HOME/wd/slow-events.jsonl" "$out/" 2>/dev/null

settle
timed release-build 3600 "$HOME/wd/release-build.log" swift build -c release --build-tests --build-system swiftbuild
settle
timed release-test "$release_cap" "$out/release-console.txt" swift test -c release --skip-build --build-system swiftbuild \
    --disable-xctest --event-stream-output-path "$HOME/wd/release-events.jsonl" --event-stream-version 6.4
cp "$HOME/wd/release-events.jsonl" "$out/" 2>/dev/null
tail -3 "$HOME/wd/release-build.log"
cd "$HOME"; rm -rf "$HOME/wd"
cat "$out/timings2.tsv"
