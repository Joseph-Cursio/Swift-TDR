#!/bin/bash
# The coverage cost study on corpus PRs (SM-8, SW-22, SW-23, WL-2), inside the Tart VM revid-corpus only (run with
# Probes/EnvProbe/Keychain/vm.sh): building a drawn PR runs third-party code. Usage: guest.sh <revid commit> [sample]
#
# <stage>/in holds this script, lib.sh, arm.sh, held.sh, hybrid.sh, selection_filters.py, revid.bundle (HEAD) and
# the sample (corpus-select.py's output). The guest already holds the corpus clones in ~/revid/clones. For each
# sample line, after an untimed resolve of the head tree (it fills SwiftPM's shared caches), two rounds:
#   revid    `revid pr --tier 2 --format json` on the landed pair, cold, with corpus build's cutoff and config: the
#            SM-8 numerator and its head build+test (E94's timing block). The arms reuse its pins (EX-10).
#   pure     arm.sh on the head tree, plain and instrumented (round 1 plain first on odd lines, round 2 the reverse)
#   held     held.sh: 6 of the head's tests, one instrumented run each
#   hybrid   hybrid.sh on R01 (base production, head tests), plain and instrumented, when the report's R01 ran a
#            non-empty selection
# Every step runs with revid's watchdog (120 s without output, 3600 s in all) and revid's current test environment
# (LC_ALL=C, E105; a fresh home with its own empty default keychain, E109).
#
# Results in out/: round<r>/timings.tsv (lib.sh's lines), round<r>/work/ (the small text files summarize.py reads:
# profile counts, export sizes, selections, picked tests), reports/<label>-r<r>.json (a summary of each revid report,
# never the report), revid.tsv (label, round, exit, wall seconds), logs/, meta.txt. A PR in out/done.txt is skipped,
# so an interrupted run resumes; one whose revid run failed goes to failed.txt and runs again.
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}" GIT_TERMINAL_PROMPT=0
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"
head=$1 sample=${2:-sample.tsv}
root="${HOME:?}/revid"; clones="$root/clones"; work="${HOME:?}/coverage-work"; arms="${TMPDIR%/}/revid-arms"
revid="$root/Swift-TDR/.build/release/revid"; config="$root/Swift-TDR/docs/corpus/revid.yml"
export STEP_CAP=3600 QUIET=120 TEST_LC_ALL=C KEYCHAIN=1

load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
git_() { git -c core.hooksPath=/dev/null -c advice.detachedHead=false "$@"; }
settle() {
    local waited=0
    while (( waited < 180 )) && awk -v l="$(load1)" 'BEGIN { exit !(l >= 3) }'; do sleep 10; waited=$((waited + 10)); done
}

# revid_run LABEL ROUND CLONE BASE HEAD CUTOFF: one Tier 2 run, its report kept in work/ for hybrid.sh and summarized
# into out/reports; the pins of its two workspaces kept as work/pins-base and work/pins-head.
revid_run() {
    local label=$1 round=$2 report="$work/$1-r$2.json" side pins t0 t1 status
    rm -rf "${arms:?}"; rm -f "${work:?}"/pins-*
    t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
    "$revid" pr --package-path "$3" --base "$4" --head "$5" --tier 2 --format json --resolution-cutoff "$6" \
        --config "$config" --keep-workspaces > "$report" 2> "$out/logs/$label-r$round-revid.err" < /dev/null
    status=$?
    t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
    printf '%s\t%s\t%s\t%s\n' "$label" "$round" "$status" "$(echo "$t1 - $t0" | bc)" >> "$out/revid.tsv"
    for side in base head; do
        pins=$(ls -d "$arms"/*/"$side"/workspace/Package.resolved 2>/dev/null | head -1)
        [[ -n $pins ]] && cp "$pins" "$work/pins-$side"
    done
    rm -rf "${arms:?}"
    /usr/bin/python3 -I - "$report" "$out/reports/$label-r$round.json" <<'PY'
import collections, json, sys
source, target = sys.argv[1:]
summary = {}
try:
    report = json.load(open(source, encoding="utf-8"))
    header, rows = report["header"], report["rows"]
    summary["timing"] = report.get("timing")
    summary["held"] = report["headline"]["held"]
    flagged = [r for r in rows if r["verdict"]["level"] != "neutral" or r["class"] == "new"
               or r["class"].startswith("modified")]
    idle = ("NOT-RUN", "\u2014", None)
    not_run = [r for r in flagged if all((r["cells"].get(a) or {}).get("label") in idle for a in ("R00", "R11"))]
    summary["flagged"] = [len(flagged), len(not_run)]
    summary["timeouts"] = any((c or {}).get("label") == "TIMEOUT" for r in rows for c in r["cells"].values())
    summary["rows"] = len(rows)
    summary["classes"] = dict(sorted(collections.Counter(r["class"] for r in rows).items()))
    summary["arms"] = [{"arm": a["arm"], "status": a["status"],
                        "selection": len((a.get("selection") or {}).get("keys") or []),
                        "swapped": len((a.get("overlay") or {}).get("swapped") or [])} for a in header["arms"]]
except Exception as error:
    summary["error"] = f"{type(error).__name__}: {error}"[:300]
json.dump(summary, open(target, "w", encoding="utf-8"), sort_keys=True, indent=1)
sys.exit("error" in summary)
PY
    local summarized=$?
    # RP-8: 0 completed, 3 partial; either leaves a report with its timing block.
    (( summarized == 0 && (status == 0 || status == 3) ))
}

# mirror ROUND LABEL: the small text files summarize.py reads, from the round's workspaces into out/.
mirror() {
    local from="$work/round$1" to="$out/round$1/work" file
    (cd "$from" && find . -path "./$2*" \( -path '*/logs/*.txt' -o -path '*/held/*.txt' \) -type f) \
        | while IFS= read -r file; do mkdir -p "$to/$(dirname "$file")"; cp "$from/$file" "$to/$file"; done
}

mkdir -p "$work" "$out/logs" "$out/reports" "$out/round1" "$out/round2"
touch "$out/done.txt" "$out/failed.txt" "$out/revid.tsv"
cd "$root/Swift-TDR" && git_ fetch -q "$in/revid.bundle" HEAD && git_ checkout -q -f --detach "$head" || exit 1
swift build -c release --product revid > "$out/logs/revid-build.log" 2>&1 || { echo "the release build failed"; exit 1; }
{
    echo "revid_commit $head"
    echo "revid_binary_sha256 $(shasum -a 256 "$revid" | cut -d' ' -f1)"
    for file in guest.sh lib.sh arm.sh held.sh hybrid.sh selection_filters.py "$sample"; do
        echo "$file sha256 $(shasum -a 256 "$in/$file" | cut -d' ' -f1)"
    done
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} >> "$out/meta.txt"

i=0
while IFS=$'\t' read -r id clone_id base tip cutoff label rank <&3; do
    [[ -z $id || $id == id ]] && continue
    i=$((i + 1)); clone="$clones/$clone_id"
    grep -qxF "$id" "$out/done.txt" && continue
    echo "[$i] $id $(date -u +%H:%M:%S)"
    if ! git_ -C "$clone" cat-file -e "$base^{commit}" 2>/dev/null || ! git_ -C "$clone" cat-file -e "$tip^{commit}" 2>/dev/null; then
        echo "  no clone or commits at $clone"; echo "$id" >> "$out/failed.txt"; continue
    fi
    for r in 1 2; do
        for path in "$out/round$r/timings.tsv"; do
            [[ -f $path ]] && { awk -F'\t' -v l="$label-r$r/" 'index($1, l) != 1' "$path" > "$work/kept"; cp "$work/kept" "$path"; }
        done
        rm -rf "${out:?}/round$r/work/$label-r$r"*
    done
    awk -F'\t' -v l="$label" '$1 != l' "$out/revid.tsv" > "$work/kept"; cp "$work/kept" "$out/revid.tsv"
    rm -rf "${work:?}/warm"; mkdir -p "$work/warm"
    git_ -C "$clone" archive "$tip" | tar -x -C "$work/warm"
    (cd "$work/warm" && swift package resolve > "$out/logs/$label-warm.log" 2>&1 < /dev/null)
    rm -rf "${work:?}/warm"
    ok=1
    for r in 1 2; do
        export TIMINGS="$out/round$r/timings.tsv"
        rw="$work/round$r"; rm -rf "${rw:?}"; mkdir -p "$rw"
        if (( (i + r) % 2 == 0 )); then order=(plain cov); else order=(cov plain); fi
        settle
        revid_run "$label" "$r" "$clone" "$base" "$tip" "$cutoff" || ok=0
        report="$work/$label-r$r.json"
        settle
        zsh "$in/arm.sh" "$clone" "$tip" "$label-r$r" "${order[0]}" "$rw" "$work/pins-head"
        settle
        zsh "$in/arm.sh" "$clone" "$tip" "$label-r$r" "${order[1]}" "$rw" "$work/pins-head"
        settle
        zsh "$in/held.sh" "$rw/$label-r$r-cov" "$clone" "$base" "$tip" "$label-r$r" 6
        rm -rf "${rw:?}/$label-r$r-plain/src/.build" "${rw:?}/$label-r$r-cov/src/.build"
        selection=$(/usr/bin/python3 -I -c 'import json, sys
d = json.load(open(sys.argv[1]))
a = [x for x in d["header"]["arms"] if x["arm"] == "R01" and x["status"] == "ran"]
print(len((a[0].get("selection") or {}).get("keys") or []) if a else 0)' "$report" 2>/dev/null || echo 0)
        if (( selection > 0 )); then
            for v in "${order[@]}"; do
                settle
                zsh "$in/hybrid.sh" "$clone" "$report" R01 "$base" "$tip" "$label-r$r" "$v" "$rw" "$work/pins-base"
                rm -rf "${rw:?}/$label-r$r-R01-$v/src/.build"
            done
        fi
        mirror "$r" "$label-r$r"
        rm -rf "${rw:?}"
    done
    rm -f "${work:?}/$label"-r*.json "${work:?}"/pins-*
    if (( ok )); then echo "$id" >> "$out/done.txt"; else echo "$id" >> "$out/failed.txt"; echo "  failed"; fi
done 3< "$in/$sample"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
echo "done: $i PRs"
