#!/bin/bash
# VA-8's per-commit cost, inside the Tart VM revid-corpus only (run with Probes/EnvProbe/Keychain/vm.sh):
# building a drawn PR runs third-party code. Usage: guest.sh <revid commit> [sample file] [history file]
#
# <stage>/in holds this script, revid.bundle (HEAD), clones/ (corpus fetch's), the sample (select.py) and the
# history (history.py). For each sample line:
#   revid   `revid pr --tier 2` on the whole PR, merge base to PR head, cold: the denominator of VA-8.
#   walk    the sweep's pure arms (CM-18): one working directory holding the anchor, built cold, then each
#           commit checked out over it (only changed files get a new mtime) and built incrementally; after
#           each build, the commit's own tests as revid's pure arm runs them (one `swift test` per
#           framework, revid's arguments, pinned environment, fresh home and keychain, 120 s without activity).
#           When the test build fails, `build-production` asks whether the production code builds (not a
#           sweep cost); if it does, `repair-<r>` empties the test files with errors and builds again (EX-4's
#           repair, simplified: whole builds, at most 5). states.tsv: built, repaired, production or broken.
#   windows after the walk, `revid pr` on base..commit, cold, where base is the nearest earlier step whose
#           production builds (CM-6's widening): --tier 2 when the window has a non-unchanged row, else
#           --tier 0 when a test step of either side exited nonzero (a flip EX-5 repeats, EX-9's reruns). Only
#           the hybrids, repeats and reruns enter the sweep (summarize.py); the walk replaces the rest.
# A `build` line only walks, without tests. A `pins` line (no Package.resolved, EX-10's cutoff applied) runs
# revid first, at --tier 0 in build mode, and the walk takes the pins of revid's base workspace, then its head
# workspace's from the first commit whose manifest differs from the anchor's.
#
# Results in out/: timings.tsv (id, k, step, seconds, exit, load before, load after; k = -1 is the whole PR),
# states.tsv (id, k, state), windows.tsv (id, k, base k, tier, moved), <n>.json and <n>-w<k>.json (a summary of
# each revid report, never the report), logs/ and meta.txt. A PR in out/done.txt is skipped, so an interrupted
# run resumes; one with a failed tool step goes to failed.txt instead and runs again.
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}" GIT_TERMINAL_PROMPT=0
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"
head=$1 sample=${2:-sample.tsv} history=${3:-history.tsv}
root="${HOME:?}/revid"; work="${HOME:?}/va8-work"; clones="$root/clones"; arms="${TMPDIR%/}/revid-arms"
revid="$root/Swift-TDR/.build/release/revid"; config="$root/Swift-TDR/docs/corpus/revid.yml"
step_cap=3600 revid_cap=10800 quiet=120
swiftbuild=(--build-system swiftbuild)

load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
git_() { git -c core.hooksPath=/dev/null -c advice.detachedHead=false "$@"; }

# watched CAP QUIET LOG ACTIVITY command...: runs the command with output to LOG; stops its process tree after
# CAP seconds, or (QUIET > 0) after QUIET seconds in which neither LOG nor anything under ACTIVITY changed, as
# revid's watchdog does (E16, E110). Prints the status (124 capped, 125 quiet) and the leader's exit time.
watched() {
    local cap=$1 silence=$2 log=$3 activity=$4; shift 4
    local marker="$log.stopped" pid
    [[ -e $marker ]] && rm -f "${marker:?}"
    "$@" > "$log" 2>&1 < /dev/null &
    pid=$!
    (
        start=$SECONDS last=$SECONDS state=
        while sleep 2; do
            if (( silence > 0 )); then
                fresh=$( { stat -f '%m %z %N' "$log"
                    find "$activity" -type f -path '*swiftpm-test-output-*' -exec stat -f '%m %z %N' {} +; } 2>/dev/null | cksum)
                [[ $fresh != "$state" ]] && { state=$fresh; last=$SECONDS; }
            fi
            why=
            (( SECONDS - start >= cap )) && why=124
            (( silence > 0 && SECONDS - last >= silence )) && why=125
            [[ -z $why ]] && continue
            victims=$(tree "$pid"); echo "$why" > "$marker"
            kill -TERM $victims; sleep 10; kill -KILL $victims $(tree "$pid"); break
        done
    ) > /dev/null 2>&1 &
    local dog=$! status ended
    wait "$pid"; status=$?; ended=$(now)
    if [[ -e $marker ]]; then wait "$dog" 2>/dev/null; status=$(cat "$marker"); rm -f "${marker:?}"
    else kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null; fi
    echo "$status $ended"
}

# timed ID K STEP CAP QUIET LOG ACTIVITY command...: one line of timings.tsv; returns the status.
timed() {
    local id=$1 k=$2 step=$3; shift 3
    local before t0 result status
    before=$(load1); t0=$(now)
    result=$(watched "$@"); status=${result% *}
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$k" "$step" "$(echo "${result#* } - $t0" | bc)" "$status" \
        "$before" "$(load1)" >> "$out/timings.tsv"
    return "$status"
}

settle() {
    local waited=0
    while (( waited < 180 )) && awk -v l="$(load1)" 'BEGIN { exit !(l >= 3) }'; do sleep 10; waited=$((waited + 10)); done
}

# tests ID K CHANNEL DIR N: one channel as SwiftArmRunner runs it (E109's keychain setup inside the timed span).
tests() {
    local run="$work/run" channel
    rm -rf "${work:?}/run"; mkdir -p "$run/home" "$run/tmp"
    if [[ $3 == swift-testing ]]; then
        channel=(--disable-xctest --event-stream-output-path "$run/events.jsonl" --event-stream-version 6.4)
    else
        channel=(--parallel --disable-swift-testing --xunit-output "$run/xunit.xml")
    fi
    timed "$1" "$2" "test-$3" "$step_cap" "$quiet" "$work/test.log" "$run/tmp" \
        env -i PATH="$PATH" USER="$USER" LOGNAME="${LOGNAME:-$USER}" ${DEVELOPER_DIR:+DEVELOPER_DIR="$DEVELOPER_DIR"} \
        HOME="$run/home" CFFIXED_USER_HOME="$run/home" TMPDIR="$run/tmp/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=C \
        /bin/bash -c 'k="$HOME/Library/Keychains/revid-test.keychain-db"
            mkdir -p "$HOME/Library/Keychains" "$HOME/Library/Preferences"
            security create-keychain -p "" "$k"; security set-keychain-settings "$k"; security unlock-keychain -p "" "$k"
            security list-keychains -d user -s "$k"; security default-keychain -d user -s "$k"
            cd "$1" && shift && exec swift test --skip-build --build-system swiftbuild "$@"' tests "$4" "${channel[@]}"
    local status=$?
    tail -c 200000 "$work/test.log" > "$out/logs/$5-$2-$3.log"
    return "$status"
}

# build ID K STEP BIN: one whole test build in the current directory, its bundles deleted first as revid does.
build() {
    [[ -n $4 && -d $4 ]] && find "$4" -maxdepth 1 -name '*.xctest' -exec rm -rf {} +
    timed "$1" "$2" "$3" "$step_cap" 0 "$work/build.log" "$work" \
        swift build --build-tests "${swiftbuild[@]}" --no-color-diagnostics
}

# repair ID K DIR BIN: after a failed test build, empties the test files its errors name and builds again.
repair() {
    local round files file fresh
    for round in 1 2 3 4 5; do
        files=$(grep -oE '^/[^:]+[.]swift:[0-9]+:[0-9]+: error:' "$work/build.log" | cut -d: -f1 | sort -u | grep -F "$3/Tests/")
        [[ -n $files ]] || return 1
        fresh=0
        while IFS= read -r file; do [[ -s $file ]] && { : > "$file"; fresh=1; }; done <<< "$files"
        (( fresh )) || return 1
        find "$3/Tests" -name '*.swift' -exec touch {} +
        build "$1" "$2" "repair-$round" "$4" && return 0
    done
    return 1
}

# walk ID CLONE MODE N: the sweep's pure arms; returns nonzero when a tool step failed.
walk() {
    local id=$1 clone=$2 mode=$3 repo="$work/walk.git" dir="$work/walk" bin= k kind sha channels channel state
    local bad=0 anchor= headpins=0
    rm -rf "${work:?}/walk.git" "${work:?}/walk"; mkdir -p "$dir"
    git_ clone -q --bare --shared "$clone" "$repo" || return 1
    while IFS=$'\t' read -r k kind sha channels <&4; do
        timed "$id" "$k" checkout 600 0 "$work/checkout.log" "$work" \
            git -c core.hooksPath=/dev/null --git-dir="$repo" --work-tree="$dir" checkout -q -f --detach "$sha" \
            || { echo "  checkout $k failed"; return 1; }
        if ! git --git-dir="$repo" cat-file -e "$sha:Package.resolved" 2>/dev/null; then
            if [[ $k == 0 && -f $work/pins-$4-base ]]; then
                cp "$work/pins-$4-base" "$dir/Package.resolved"
            elif [[ $k != 0 && $headpins == 0 && -f $work/pins-$4-head ]] \
                && ! git --git-dir="$repo" diff --quiet "$anchor" "$sha" -- 'Package*.swift'; then
                cp "$work/pins-$4-head" "$dir/Package.resolved"; headpins=1
            fi
        fi
        cd "$dir" || return 1
        if [[ $k == 0 ]]; then
            anchor=$sha
            timed "$id" 0 resolve "$step_cap" 0 "$work/resolve.log" "$work" swift package resolve || bad=1
            bin=$(swift build --show-bin-path "${swiftbuild[@]}" 2>/dev/null | tail -1)
        fi
        state=built
        if ! build "$id" "$k" build "$bin"; then
            tail -c 20000 "$work/build.log" > "$out/logs/$4-$k-build.log"
            grep -qiE 'No space left|Could not resolve host|unable to access' "$work/build.log" && bad=1
            cp "$work/build.log" "$work/first.log"
            if timed "$id" "$k" build-production "$step_cap" 0 "$work/production.log" "$work" \
                swift build "${swiftbuild[@]}" --no-color-diagnostics; then
                state=production
                cp "$work/first.log" "$work/build.log"
                [[ $mode == cost ]] && repair "$id" "$k" "$dir" "$bin" && state=repaired
            else
                state=broken
            fi
        fi
        printf '%s\t%s\t%s\n' "$id" "$k" "$state" >> "$out/states.tsv"
        if [[ $mode == cost && $channels != - && ( $state == built || $state == repaired ) ]]; then
            for channel in ${channels//,/ }; do tests "$id" "$k" "$channel" "$dir" "$4"; done
        fi
        cd "$work" || return 1
    done 4< <(awk -F'\t' -v id="$id" '$1 == id && $2 != "" && ($2 == 0 || $7 == "changed") {
        print $2 "\t" $3 "\t" $4 "\t" ($11 == "" ? "-" : $11) }' "$in/$history")
    rm -rf "${work:?}/walk.git" "${work:?}/walk"
    return "$bad"
}

# revid_run ID K CLONE BASE HEAD CUTOFF NAME TIER STEP: one `revid pr`, summarized into out/NAME.json.
revid_run() {
    local report="$work/report.json" status side pins
    timed "$1" "$2" "$9" "$revid_cap" 0 "$work/revid.err" "$work" /bin/bash -c \
        '"$0" pr --package-path "$1" --base "$2" --head "$3" --tier "$7" --format json --resolution-cutoff "$4" --config "$5" --keep-workspaces > "$6"' \
        "$revid" "$3" "$4" "$5" "$6" "$config" "$report" "$8"
    /usr/bin/python3 -I - "$report" "$out/$7.json" "$1" "$2" <<'PY'
import collections, json, sys
source, target, pr, k = sys.argv[1:]
summary = {"id": pr, "k": int(k)}
try:
    report = json.load(open(source, encoding="utf-8"))
    header, rows = report.get("header", {}), report.get("rows", [])
    summary["timing"] = report.get("timing")
    summary["arms"] = [{key: str(a.get(key) or "")[:300] for key in ("arm", "status", "status_detail")}
                       for a in header.get("arms", [])]
    summary["resolution"] = [d[:200] for d in header.get("disclosures", []) if "EX-10" in d]
    summary["rows"] = len(rows)
    summary["classes"] = dict(sorted(collections.Counter(r.get("class") or "?" for r in rows).items()))
    cells = collections.defaultdict(collections.Counter)
    for r in rows:
        for arm, cell in (r.get("cells") or {}).items():
            cells[arm][(cell.get("outcome") or {}).get("kind", "?")] += 1
    summary["cells"] = {arm: dict(sorted(c.items())) for arm, c in sorted(cells.items())}
except Exception as error:
    summary["error"] = f"{type(error).__name__}: {error}"[:300]
json.dump(summary, open(target, "w", encoding="utf-8"), sort_keys=True, indent=1)
sys.exit("error" in summary)
PY
    status=$?
    if [[ $2 == -1 ]]; then
        for side in base head; do
            pins=$(ls -d "$arms"/*/"$side"/workspace/Package.resolved 2>/dev/null | head -1)
            [[ -n $pins ]] && cp "$pins" "$work/pins-$7-$side"
        done
    fi
    rm -rf "${arms:?}"; rm -f "${work:?}/report.json"
    return "$status"
}

# windows ID CLONE CUTOFF N: the revid runs the sweep needs beside the walk (header).
windows() {
    local id=$1 clone=$2 k kind sha tree moved state base= basek= last= red tier status=0
    while IFS=$'\t' read -r k kind sha tree moved <&5; do
        if [[ $tree == same ]]; then
            [[ $basek == "$last" ]] && { base=$sha; basek=$k; }
            last=$k; continue
        fi
        state=$(awk -F'\t' -v id="$id" -v k="$k" '$1 == id && $2 == k { s = $3 } END { print s }' "$out/states.tsv")
        if [[ -z $state || $state == broken ]]; then last=$k; continue; fi
        if [[ -n $base && ( $kind == commit || $kind == merge ) ]]; then
            if [[ $basek != "$last" ]]; then
                moved=$("$revid" classify --package-path "$clone" --base "$base" --head "$sha" --format json --config "$config" \
                    | /usr/bin/python3 -I -c 'import json, sys
print(sum(r["class"] != "unchanged" for r in json.load(sys.stdin)["result"]["rows"]))')
            fi
            red=$(awk -F'\t' -v id="$id" -v a="$basek" -v b="$k" \
                '$1 == id && ($2 == a || $2 == b) && $3 ~ /^test-/ && $5 != 0 { n++ } END { print n + 0 }' "$out/timings.tsv")
            tier=
            if [[ ${moved:-1} != 0 ]]; then tier=2; elif (( red > 0 )); then tier=0; fi
            printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$k" "$basek" "${tier:--}" "${moved:-?}" >> "$out/windows.tsv"
            if [[ -n $tier ]]; then
                settle
                revid_run "$id" "$k" "$clone" "$base" "$sha" "$3" "$4-w$k" "$tier" window || status=1
            fi
        fi
        base=$sha; basek=$k; last=$k
    done 5< <(awk -F'\t' -v id="$id" '$1 == id && $2 != "" {
        print $2 "\t" $3 "\t" $4 "\t" ($2 == 0 ? "changed" : $7) "\t" ($9 == "" ? 0 : $9) }' "$in/$history")
    return "$status"
}

mkdir -p "$work" "$out/logs"
touch "$out/done.txt" "$out/failed.txt" "$out/timings.tsv" "$out/states.tsv" "$out/windows.tsv"
rm -rf "${arms:?}"
cd "$root/Swift-TDR" && git_ fetch -q "$in/revid.bundle" HEAD && git_ checkout -q -f --detach "$head" || exit 1
swift build -c release --product revid > "$out/logs/revid-build.log" 2>&1 || { echo "the release build failed"; exit 1; }
rsync -a --delete "$in/clones/" "$clones/" || exit 1
{
    echo "revid_commit $head"
    echo "revid_binary_sha256 $(shasum -a 256 "$revid" | cut -d' ' -f1)"
    for file in guest.sh "$sample" "$history"; do echo "$file sha256 $(shasum -a 256 "$in/$file" | cut -d' ' -f1)"; done
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} >> "$out/meta.txt"

n=0
while IFS=$'\t' read -r id clone_id base tip cutoff mode pins order commits <&3; do
    [[ -z $id ]] && continue
    n=$((n + 1)); clone="$clones/$clone_id"; ok=1
    grep -qxF "$id" "$out/done.txt" && continue
    for path in "$out/timings.tsv" "$out/states.tsv" "$out/windows.tsv" "$out/failed.txt"; do
        awk -F'\t' -v id="$id" '$1 != id' "$path" > "$work/kept"; cp "$work/kept" "$path"
    done
    rm -f "${out:?}/${n:?}.json" "${out:?}/${n:?}"-w*.json "${work:?}"/pins-*
    echo "[$n] $id $mode $pins $order $commits commits $(date -u +%H:%M:%S)"
    rm -rf "${work:?}/warm"; mkdir -p "$work/warm"
    git_ -C "$clone" archive "$tip" | tar -x -C "$work/warm"
    (cd "$work/warm" && timed "$id" -1 warm-resolve "$step_cap" 0 "$work/warm.log" "$work" swift package resolve) || ok=0
    rm -rf "${work:?}/warm"
    if [[ $mode == cost ]]; then
        if [[ $order == walk-first ]]; then settle; walk "$id" "$clone" cost "$n" || ok=0; fi
        settle; revid_run "$id" -1 "$clone" "$base" "$tip" "$cutoff" "$n" 2 revid || ok=0
        if [[ $order == revid-first ]]; then settle; walk "$id" "$clone" cost "$n" || ok=0; fi
        windows "$id" "$clone" "$cutoff" "$n" || ok=0
    else
        if [[ $pins == pins ]]; then revid_run "$id" -1 "$clone" "$base" "$tip" "$cutoff" "$n" 0 pins || ok=0; fi
        settle; walk "$id" "$clone" build "$n" || ok=0
    fi
    if (( ok )); then echo "$id" >> "$out/done.txt"; else echo "$id" >> "$out/failed.txt"; echo "  failed"; fi
done 3< "$in/$sample"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
echo "done: $n PRs"
