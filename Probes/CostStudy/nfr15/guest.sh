#!/bin/bash
# Runs inside the VM (vm-run.sh): for each sample line on standard input, a cold `build + test` of the
# head and a tier-2 `revid pr`, in the line's order. Arguments: <revid checkout> <clones dir> <out dir>.
#
# The cold reference: the head exported with `git archive` into a fresh directory (an empty `.build`),
# `swift build --build-tests` then `swift test --skip-build`, both with revid's `--build-system
# swiftbuild` (SwiftWorkspace.buildSystem), in the account's own environment, as a developer runs them.
# SwiftPM's shared caches are warm for both measurements: a throwaway `swift package resolve` of the
# head comes first (the corpus build fetched every dependency already). revid runs as `corpus build`
# runs it (RevidRunner) at `--tier 2`, timed from outside as a whole process (NFR-15's wall-clock).
#
# Before each of the two measurements (the reference, and revid) the load is let settle (settle); the
# reference's test step follows its build directly. Writes <out>/timings.tsv (id, step, seconds, exit, load1 before, load1 after) and <out>/<n>.json, a
# summary of each revid report (its timing block, arm statuses, row counts); never the report itself.
set -uo pipefail
checkout=$1 clones=$2 out=$3
revid="$checkout/.build/release/revid"
config="$checkout/docs/corpus/revid.yml"
work="$HOME/nfr15-work"
step_cap=3600     # seconds per reference step
revid_cap=10800   # seconds per revid run (revid has its own watchdogs)
mkdir -p "$out"
: > "$out/timings.tsv"

load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
# The guest's /usr/bin/python3 (3.9) gives a per-process monotonic clock; Perl's CLOCK_MONOTONIC is system-wide.
now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }

# tree PID: PID and all its descendants, by parent links.
tree() {
    local pid
    echo "$1"
    for pid in $(pgrep -P "$1"); do tree "$pid"; done
}

# capped SECONDS LOG command...: runs the command with output to LOG and, after SECONDS, sends SIGTERM to
# the processes linked to it by parent at that moment, then SIGKILL 30 s later to those and to whatever
# is linked to it then. A tree, not a process group: SwiftPM puts each test process in a group of its own
# (E16), so a group kill misses swiftpm-testing-helper and xctest, which are children of the running
# swift-test. (macOS exposes no session id to ps or pkill.) A descendant whose parent had already exited
# was reparented to launchd and is not reached. Prints the exit status (124 when capped) and the
# monotonic time at which the step's leader exited, before any SIGKILL grace, so the timed span ends
# there.
#
# The run of 2026-12-09 used an earlier version that signalled only the step's process group (and whose
# SIGKILL was cancelled once the leader exited), so the one capped step, swift-homomorphic-encryption
# #291's reference test, may have left its test helper running into that PR's revid run.
capped() {
    local cap=$1 log=$2; shift 2
    local marker="$log.capped"
    rm -f "$marker"
    "$@" > "$log" 2>&1 &
    local pid=$!
    (
        sleep "$cap"
        victims=$(tree "$pid")
        touch "$marker"
        kill -TERM $victims
        sleep 30
        kill -KILL $victims $(tree "$pid")
    ) > /dev/null 2>&1 &
    local watchdog=$!
    wait "$pid"
    local status=$? ended
    ended=$(now)   # the step's end: the SIGKILL round below is not part of the step
    if [[ -e $marker ]]; then
        wait "$watchdog" 2>/dev/null   # let the SIGKILL round run, outside the timed span
        status=124
        rm -f "$marker"
    else
        kill "$watchdog" 2>/dev/null
        wait "$watchdog" 2>/dev/null
    fi
    echo "$status $ended"
}

# timed ID STEP LOG CAP command...
timed() {
    local id=$1 step=$2 log=$3 cap=$4; shift 4
    local before after t0 t1 status result
    before=$(load1); t0=$(now)
    result=$(capped "$cap" "$log" "$@")
    status=${result% *}; t1=${result#* }; after=$(load1)
    printf '%s\t%s\t%.3f\t%s\t%s\t%s\n' "$id" "$step" "$(echo "$t1 - $t0" | bc)" "$status" "$before" "$after" >> "$out/timings.tsv"
}

# settle: waits until the 1-minute load is below 3, for at most 180 s, so one measurement's (or the
# boot's) load does not carry into the next.
settle() {
    local waited=0
    while (( waited < 180 )) && awk -v l="$(load1)" 'BEGIN { exit !(l >= 3) }'; do
        sleep 10
        waited=$((waited + 10))
    done
}

export_head() { # clone sha dest
    rm -rf "$3"; mkdir -p "$3"
    git -C "$1" archive "$2" | tar -x -C "$3"
}

reference() { # id clone head n
    local dir="$work/ref-$4"
    export_head "$2" "$3" "$dir"
    (cd "$dir" && timed "$1" ref-build "$work/ref-$4-build.log" "$step_cap" swift build --build-tests --build-system swiftbuild)
    (cd "$dir" && timed "$1" ref-test "$work/ref-$4-test.log" "$step_cap" swift test --skip-build --build-system swiftbuild)
    rm -rf "$dir"
}

tier2() { # id clone base head cutoff n
    timed "$1" revid "$work/revid-$6.err" "$revid_cap" /bin/bash -c \
        '"$0" pr --package-path "$1" --base "$2" --head "$3" --tier 2 --format json --resolution-cutoff "$4" --config "$5" > "$6"' \
        "$revid" "$2" "$3" "$4" "$5" "$config" "$work/revid-$6.json"
    python3 -I - "$work/revid-$6.json" "$out/$6.json" "$1" <<'PY'
import json, sys
source, target, pr = sys.argv[1], sys.argv[2], sys.argv[3]
summary = {"id": pr}
try:
    report = json.load(open(source, encoding="utf-8"))
    summary["timing"] = report.get("timing")
    header = report.get("header", {})
    summary["arms"] = [{"arm": a.get("arm"), "status": a.get("status"),
                        "status_detail": (a.get("status_detail") or "")[:200]} for a in header.get("arms", [])]
    summary["tier"] = header.get("tier")
    rows = report.get("rows", [])
    classes = {}
    for row in rows:
        key = row.get("class") or row.get("change_class") or "?"
        classes[key] = classes.get(key, 0) + 1
    summary["rows"] = len(rows)
    summary["row_classes"] = dict(sorted(classes.items()))
except Exception as error:  # an unreadable report is recorded, not fatal
    summary["error"] = f"{type(error).__name__}: {error}"[:300]
json.dump(summary, open(target, "w", encoding="utf-8"), sort_keys=True, indent=1)
PY
}

mkdir -p "$work"
n=0
while IFS=$'\t' read -r id clone_id base head cutoff order; do
    [[ -z $id ]] && continue
    n=$((n + 1))
    clone="$clones/$clone_id"
    echo "[$n] $id ($order)"
    warm="$work/warm-$n"
    export_head "$clone" "$head" "$warm"
    (cd "$warm" && timed "$id" warm-resolve "$work/warm-$n.log" "$step_cap" swift package resolve)
    rm -rf "$warm"
    settle
    if [[ $order == ref-first ]]; then
        reference "$id" "$clone" "$head" "$n"
        settle
        tier2 "$id" "$clone" "$base" "$head" "$cutoff" "$n"
    else
        tier2 "$id" "$clone" "$base" "$head" "$cutoff" "$n"
        settle
        reference "$id" "$clone" "$head" "$n"
    fi
    rm -f "$work/revid-$n.json"
done
echo "done: $n PRs"
