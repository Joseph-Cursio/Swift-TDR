#!/bin/bash
# crash-vm.sh <revid commit> [list]: EX-9's crash-rerun cost on tuning-1 packages, with traps early, part way
# through and after the rest of the target's run (#19). In the Tart VM revid-corpus only (run with
# Probes/EnvProbe/Keychain/vm.sh): building and testing the packages runs third-party code. <stage>/in holds
# this script, make-repo.sh, streams.py, the list (crash-vm.tsv unless [list] names another file there) and
# revid.bundle (this repository's HEAD); results land in <stage>/out.
#
# crash-vm.tsv: tuning-1 PRs whose two sides build without compile repair (build.json `builds`), one per
# repository, the ones with the most Swift Testing `@Test` declarations in one test target; its columns are
# id, clone id, sha (the PR's landed head), the corpus build's cutoff, test target, declarations.
# For each line, a two-commit repository from make-repo.sh (base: the sha's tree; head: one planted Swift
# Testing test, a free function `revidCrashProbe()`, in the target), in this order:
#   pass   the control (the planted test passes);
#   free   traps at once;
#   mid    in R11's full run (the only unfiltered run), traps at about the middle of the control's
#          planted-target segment: sleeps half the segment minus the planted test's start offset in the
#          control; skipped when the segment is under 0.5 s or the sleep would be under 0.01 s;
#   late   sleeps the rest of that segment after the planted test's start, plus 5 s, then traps (the idle gap
#          the watchdog sees is about 5 s);
# (the delays come from the control's segment, and Swift Testing's order varies between runs, so
# out/delays.tsv also records, per delay run, where the trap was observed: `late` when it was the only
# test running and none was left unstarted, `mid` otherwise; tables go by that, not by the variant name)
# each through `revid pr --base HEAD~1 --head HEAD --tier 2 --resolution-cutoff <cutoff> --config
# docs/corpus/revid.yml --format json --keep-workspaces`, as the corpus build configures it. Per run:
# out/<label>.1.json and .stderr (label <pr slug>-<variant>), a runs.tsv line in run.sh's format (so
# summarize.py reads them), every arm's runs/N/events.jsonl and console.txt copied to out/streams/<label>/,
# and streams.py's reading of R11's full run in out/streams.tsv (label, then its key=value pairs). The run
# directory is removed afterwards. A revid run is stopped after 2,400 s (SIGTERM, then SIGKILL 30 s later,
# to it and its descendants). SwiftPM's caches are the guest's own, warm.
set -uo pipefail
# revid's run directory is under FileManager's temporary directory: TMPDIR, else the user's temp dir.
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1; list=${2:-crash-vm.tsv}
work="$HOME/revid"
repos="$work/crash-repos"
arms="${TMPDIR%/}/revid-arms"
cap=2400

load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }

cd "$work/Swift-TDR" || exit 1
git fetch -q "$in/revid.bundle" HEAD && git checkout -q -f --detach "$head" || exit 1
echo "== release build"
swift build -c release --product revid > "$out/revid-build.log" 2>&1 \
    || { echo "error: the release build failed" >&2; tail -20 "$out/revid-build.log"; exit 1; }
revid="$work/Swift-TDR/.build/release/revid"
config="$work/Swift-TDR/docs/corpus/revid.yml"
{
    echo "revid_commit $head"
    echo "list $list"
    echo "revid_binary_sha256 $(shasum -a 256 "$revid" | cut -d' ' -f1)"
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/meta.txt"
: > "$out/runs.tsv"; : > "$out/streams.tsv"; : > "$out/delays.tsv"
mkdir -p "$arms" "$repos"

# run LABEL REPO CUTOFF: one revid run, its outputs and the copied streams; prints R11's reading.
run() {
    local label=$1 repo=$2 cutoff=$3 before after r ub ua lb la t0 t1 wall pid waited ec dir arm n f
    before=$(ls "$arms")
    ub=$(uptime); lb=$(load1); t0=$(now)
    (cd "$repo" && exec "$revid" pr --package-path "$repo" --base HEAD~1 --head HEAD --tier 2 \
        --resolution-cutoff "$cutoff" --config "$config" --format json --keep-workspaces) \
        > "$out/$label.1.json" 2> "$out/$label.1.stderr" &
    pid=$!; waited=0
    while kill -0 "$pid" 2>/dev/null; do
        sleep 5; waited=$((waited + 5))
        if (( waited == cap )); then
            echo "  $label: stopped after $cap s" >&2
            kill -TERM $(tree "$pid") 2>/dev/null
        elif (( waited == cap + 30 )); then
            kill -KILL $(tree "$pid") 2>/dev/null
        fi
    done
    wait "$pid"; ec=$?
    t1=$(now); ua=$(uptime); la=$(load1)
    wall=$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.1f", b - a }')
    printf '%s\t1\t%d\t%s\t%s\t%s\t%s\t%s\n' "$label" "$ec" "$wall" "$lb" "$la" "$ub" "$ua" >> "$out/runs.tsv"
    after=$(ls "$arms")
    r=$(comm -13 <(echo "$before" | sort) <(echo "$after" | sort) | head -1)
    echo "$label exit=$ec wall=$wall run=${r:-none}"
    [[ -n $r ]] || { echo "  $label: no new run directory" >&2; return 0; }
    for dir in "$arms/$r"/R*/runs/*; do
        [[ -d $dir ]] || continue
        arm=$(basename "$(dirname "$(dirname "$dir")")"); n=$(basename "$dir")
        mkdir -p "$out/streams/$label/$arm/runs/$n"
        for f in events.jsonl console.txt; do
            [[ -f $dir/$f ]] && cp "$dir/$f" "$out/streams/$label/$arm/runs/$n/"
        done
    done
    rm -rf "${arms:?}/$r"
    if [[ -d $out/streams/$label/R11 ]]; then
        printf '%s\t%s\n' "$label" "$(/usr/bin/python3 -I "$in/streams.py" arm "$out/streams/$label/R11" 2>&1)" >> "$out/streams.tsv"
    else
        printf '%s\tno R11 runs\n' "$label" >> "$out/streams.tsv"
    fi
    tail -1 "$out/streams.tsv"
}

while IFS=$'\t' read -r id clone sha cutoff target decls; do
    [[ -z $id || $id == \#* ]] && continue
    slug=$(echo "$id" | tr '/#' '--')
    echo "== $id ($target, $decls declarations)"
    src="$work/clones/$clone"
    [[ -d $src ]] || { echo "  no clone $src" >&2; continue; }
    for variant in pass free; do
        zsh "$in/make-repo.sh" "$src" "$sha" "$target" "$repos/$slug-$variant" "$variant" > /dev/null || continue 2
        run "$slug-$variant" "$repos/$slug-$variant" "$cutoff"
    done
    # The control's planted-target segment in R11's full run decides the two delays.
    control=$(awk -F'\t' -v l="$slug-pass" '$1 == l && $2 ~ /^run=/ { print $2; exit }' "$out/streams.tsv")
    seg=$(echo "$control" | sed -n 's/.* seconds=\([0-9.][0-9.]*\).*/\1/p')
    start=$(echo "$control" | sed -n 's/.* planted_started=\([0-9.][0-9.]*\).*/\1/p')
    if [[ -z $seg || -z $start ]]; then
        echo "  $id: no control segment or planted start; mid and late skipped" >&2
        printf '%s\tskipped: no control reading\n' "$slug" >> "$out/delays.tsv"
    else
        mid=$(awk -v s="$seg" -v p="$start" 'BEGIN { d = s / 2 - p; if (s < 0.5 || d < 0.01) print ""; else printf "%.3f", d }')
        late=$(awk -v s="$seg" -v p="$start" 'BEGIN { d = s - p + 5; printf "%.3f", d }')
        echo "  segment $seg s, planted start $start s: mid ${mid:-skipped}, late $late s"
        printf '%s\tsegment=%s planted_started=%s mid=%s late=%s\n' "$slug" "$seg" "$start" "${mid:-skipped}" "$late" >> "$out/delays.tsv"
        for variant in mid late; do
            [[ $variant == mid ]] && delay=$mid || delay=$late
            [[ -n $delay ]] || continue
            zsh "$in/make-repo.sh" "$src" "$sha" "$target" "$repos/$slug-$variant" delay "$delay" > /dev/null || continue
            run "$slug-$variant" "$repos/$slug-$variant" "$cutoff"
            obs=$(tail -1 "$out/streams.tsv" | awk -F'\t' '{ r = $2; n = $2
                if (r !~ / running=/) { print "unknown"; exit }
                sub(/.* running=/, "", r); sub(/ .*/, "", r); sub(/.* not_started=/, "", n); sub(/ .*/, "", n)
                print (r == 1 && n == 0) ? "late" : "mid" }')
            printf '%s-%s\tdelay=%s observed=%s\n' "$slug" "$variant" "$delay" "$obs" >> "$out/delays.tsv"
        done
    fi
    rm -rf "$repos/$slug"-*
done < "$in/$list"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
echo "left: $(ls "$arms" | wc -l | tr -d ' ') run directories"
