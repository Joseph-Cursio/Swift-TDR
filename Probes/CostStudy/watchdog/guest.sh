#!/bin/bash
# Guest only (vm.sh): apple/swift-homomorphic-encryption #291, the NFR-15 study's bounded PR, under SW-20's
# watchdog. Arguments: the revid commit (in.revid.bundle), then `revid-only` to skip the plain run. Writes to
# the out share:
#   plain-events.jsonl, plain-console.txt  a plain `swift test` of the head (Swift Testing, revid's stream
#                                          version), capped at PLAIN_CAP seconds
#   cpu.tsv                                every 30 s during it: time, load1, and each test helper's %CPU
#                                          and thread count
#   report-default.json, revid.err         `revid pr --tier 2` as the study ran it (docs/corpus/revid.yml)
#   timings.tsv                            step, seconds, exit status, load before
set -uo pipefail
mode=${2:-full}
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; rev=$1
plain_cap=${PLAIN_CAP:-7200} revid_cap=${REVID_CAP:-10800}
work="$HOME/revid"; clone="$work/clones/816358583"
base=55c558f598049ca4cde4cd801d19fb45425d799c head=147b847bbaa7da44cb14b76d80d20e698215124a cutoff=2026-03-06

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
capped() { # cap log command...: exit status (124 when capped) and the leader's exit time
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
timed() { # step cap log command...
    local step=$1 cap=$2 log=$3; shift 3
    local before t0 result
    before=$(load1); t0=$(now)
    result=$(capped "$cap" "$log" "$@")
    printf '%s\t%.3f\t%s\t%s\n' "$step" "$(echo "${result#* } - $t0" | bc)" "${result% *}" "$before" >> "$out/timings.tsv"
}
settle() { local waited=0; while (( waited < 180 )) && awk -v l="$(load1)" 'BEGIN { exit !(l >= 3) }'; do sleep 10; waited=$((waited + 10)); done; }
sampler() { # every 30 s: seconds since start, load1, pid:%cpu:threads of each test helper / xctest
    local t0; t0=$(now)
    while :; do
        local line; line="$(echo "$(now) - $t0" | bc)	$(load1)	"
        for pid in $(pgrep -f 'swiftpm-testing-helper|/xctest '); do
            line+="$pid:$(ps -o pcpu= -p "$pid" | tr -d ' '):$(($(ps -M -p "$pid" 2>/dev/null | wc -l) - 1)) "
        done
        echo "$line" >> "$out/cpu.tsv"
        sleep 30
    done
}

cd "$work/Swift-TDR"
git fetch -q "$in/revid.bundle" "+refs/*:refs/remotes/bundle/*" && git checkout -q -f --detach "$rev" || exit 1
swift build -c release --product revid 2>&1 | tail -1
: > "$out/timings.tsv"; : > "$out/cpu.tsv"

pkg="$HOME/wd/pkg"; rm -rf "$HOME/wd"; mkdir -p "$pkg"
git -C "$clone" archive "$head" | tar -x -C "$pkg"
cd "$pkg"
swift package resolve > "$HOME/wd/resolve.log" 2>&1
if [[ $mode != revid-only ]]; then
timed build 3600 "$HOME/wd/build.log" swift build --build-tests --build-system swiftbuild
settle
sampler & sampler_pid=$!
timed plain-test "$plain_cap" "$out/plain-console.txt" swift test --skip-build --build-system swiftbuild --disable-xctest \
    --event-stream-output-path "$out/plain-events.jsonl" --event-stream-version 6.4
kill "$sampler_pid" 2>/dev/null; wait "$sampler_pid" 2>/dev/null
fi
cd "$HOME"; rm -rf "$HOME/wd"
settle
timed revid "$revid_cap" "$out/revid.err" /bin/bash -c \
    '"$0" pr --package-path "$1" --base "$2" --head "$3" --tier 2 --format json --resolution-cutoff "$4" --config "$5" > "$6"' \
    "$work/Swift-TDR/.build/release/revid" "$clone" "$base" "$head" "$cutoff" "$work/Swift-TDR/docs/corpus/revid.yml" \
    "$out/report-default.json"
cat "$out/timings.tsv"
