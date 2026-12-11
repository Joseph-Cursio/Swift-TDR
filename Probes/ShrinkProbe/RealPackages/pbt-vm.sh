#!/bin/bash
# pbt-vm.sh <revid commit> [list]: SW-20 on real property tests (#18). In the Tart VM revid-corpus only
# (run with Probes/EnvProbe/Keychain/vm.sh): building and testing the packages runs third-party code.
# <stage>/in holds this script, props.py, mutate.py, durations.py, the list (pbt-vm.tsv unless [list] names
# another file there) and revid.bundle (this repository's HEAD); results land in <stage>/out.
#
# pbt-vm.tsv: public SwiftPM packages that use swift-property-based (repository, package directory, sha,
# propertyCheck uses). Per package, in out/<slug>/ (slug: the repository with `/` as `-`):
#   1. fetch the sha from GitHub (depth 1, no hooks), build its tests (debug, swiftbuild, as revid builds);
#      the property tests are props.py's; the resolved swift-property-based version is recorded;
#   2. green: one `swift test` of the property tests (`--filter` props.py's regex, Swift Testing only, its
#      event stream kept); a property that fails or does not finish here is left out of what follows;
#   3. mutants: mutate.py's sites in rank order, one at a time: apply, incremental build (a mutant that does
#      not compile is reverted and skipped), the property tests again; a property that fails, or is still
#      running when the run is stopped (read from the live streams when the channel file is missing, E110),
#      is red; a stopped run with no red property is `stopped`, not `survived`. Each red property name
#      (at most 3 per mutant, unfinished ones first, then the longest) runs alone, `--filter
#      '[./]<name>\('`, as EX-9 runs a test alone: its seconds in the stream, testStarted to testEnded,
#      are the trial plus the whole shrink (reds.py reads them by full test ID). Stops after 4 mutants
#      with a red property, 20 mutants tried, or 35 minutes of mutants;
#   4. revid: when a mutant made a property red, the one whose alone run took longest becomes a two-commit
#      repository (base: the sha with the mutant; head: the sha) through `revid pr --format json --config
#      docs/corpus/revid.yml --keep-workspaces`, default watchdog (120 s): R00 runs the red properties on
#      the mutant and R11 on the sha; base and head have the same tests, so the hybrids swap nothing and
#      their cells are NOT-MEANINGFUL. The report, stderr and every arm's events.jsonl and console.txt are
#      kept (a run stopped at the cap removes its run directory, so it keeps none).
# Caps: build 2,400 s, a mutant's build 900 s, a property-test run 900 s (green 1,200 s), an alone run
# 300 s, revid 3,600 s (each SIGTERM to the process tree, SIGKILL 15 s later). out/packages.tsv has one
# line per package, out/<slug>/mutants.tsv one per mutant, out/<slug>/alone.tsv one per alone run.
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
export GIT_TERMINAL_PROMPT=0 GIT_AUTHOR_NAME=probe GIT_AUTHOR_EMAIL=probe@example.invalid \
    GIT_COMMITTER_NAME=probe GIT_COMMITTER_EMAIL=probe@example.invalid
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1; list=${2:-pbt-vm.tsv}
work="$HOME/revid"
pkgs="$work/pbt"
arms="${TMPDIR%/}/revid-arms"
py=/usr/bin/python3
st=(--build-system swiftbuild)

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
# capped SECONDS LOG CMD...: runs CMD (stdin /dev/null, output to LOG) for at most SECONDS; sets rc, took and
# stopped (1 when the cap was reached). With LIVE_DIR set, the live event streams under it are copied to
# LIVE_SNAP just before the stop (SwiftPM may remove its temporary directory on SIGTERM).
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
git_() { git -c core.hooksPath=/dev/null -c advice.detachedHead=false "$@"; }

cd "$work/Swift-TDR" || exit 1
git_ fetch -q "$in/revid.bundle" HEAD && git_ checkout -q -f --detach "$head" || exit 1
echo "== release build"
swift build -c release --product revid > "$out/revid-build.log" 2>&1 \
    || { echo "error: the release build failed" >&2; tail -20 "$out/revid-build.log"; exit 1; }
revid="$work/Swift-TDR/.build/release/revid"
config="$work/Swift-TDR/docs/corpus/revid.yml"
"$revid" clean > /dev/null 2>&1   # an earlier, stopped run's arm workspaces in this guest
{
    echo "revid_commit $head"
    echo "list $list"
    echo "revid_binary_sha256 $(shasum -a 256 "$revid" | cut -d' ' -f1)"
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/meta.txt"
printf '# slug\tstatus\tbuild_s\tproperty_tests\tsites\tspb_version\tgreen_s\tgreen_red\tmutants\tred_mutants\trevid\n' > "$out/packages.tsv"
mkdir -p "$pkgs" "$arms"

# test PKG LOG EVENTS FILTER CAP: one swift test of FILTER, Swift Testing only, its event stream at EVENTS.
# Under swiftbuild the channel file exists only once swift test exits (E110), so the run gets a TMPDIR of its
# own, and when it is stopped EVENTS is the per-target live streams written there (`swiftpm-test-output-*/
# event-stream-*.jsonl`), copied just before the stop; src says which (channel, live or none).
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

while IFS=$'\t' read -r repo pkgdir sha uses <&3; do
    [[ -z $repo || $repo == \#* ]] && continue
    slug=${repo//\//-}
    o="$out/$slug"; mkdir -p "$o"
    dir="$pkgs/$slug"; pkg="$dir/$pkgdir"
    echo "== $repo ($pkgdir, $uses propertyCheck uses) $(date -u +%H:%M:%S)"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! { git_ -C "$dir" init -q && git_ -C "$dir" fetch -q --depth 1 "https://github.com/$repo.git" "$sha" \
            && git_ -C "$dir" checkout -q --detach FETCH_HEAD; } > "$o/fetch.log" 2>&1; then
        printf '%s\tfetch-failed\n' "$slug" >> "$out/packages.tsv"; continue
    fi
    $py -I "$in/props.py" "$pkg" > "$o/props.tsv"
    regex=$($py -I "$in/props.py" "$pkg" --regex)
    $py -I "$in/mutate.py" sites "$pkg" > "$o/sites.tsv"
    nprops=$(wc -l < "$o/props.tsv" | tr -d ' '); nsites=$(wc -l < "$o/sites.tsv" | tr -d ' ')
    [[ -n $regex ]] || { printf '%s\tno-property-tests\t\t0\t%s\n' "$slug" "$nsites" >> "$out/packages.tsv"; continue; }
    capped 2400 "$o/build.log" swift build --package-path "$pkg" "${st[@]}" --build-tests
    build_rc=$rc build_s=$took
    spb=$($py -I -c 'import json,sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    print(""); sys.exit()
for p in d.get("pins", d.get("object", {}).get("pins", [])):
    if "swift-property-based" in (p.get("location") or p.get("repositoryURL") or ""):
        print(p.get("state", {}).get("version", "")); break' "$pkg/Package.resolved")
    if (( build_rc != 0 )); then
        printf '%s\tbuild-failed\t%s\t%s\t%s\t%s\n' "$slug" "$build_s" "$nprops" "$nsites" "$spb" >> "$out/packages.tsv"
        rm -rf "$dir"; continue
    fi
    echo "  built in $build_s s; $nprops property tests, $nsites sites, swift-property-based $spb"
    test_ "$pkg" "$o/green.log" "$o/green.jsonl" "$regex" 1200
    green_s=$took; (( stopped )) && green_s="$green_s(stopped,$src)"
    $py -I "$in/durations.py" "$o/green.jsonl" "$o/props.tsv" > "$o/green.tsv" 2>/dev/null
    awk -F'\t' '$2 == "failed" || $2 == "running" { print $1 }' "$o/green.tsv" | sort -u > "$o/green-red.txt"
    green_red=$(wc -l < "$o/green-red.txt" | tr -d ' ')
    echo "  green run $green_s s, $green_red red or unfinished (left out)"

    printf '# mutant\trank\tfile\tline\toperator\tresult\tbuild_s\ttest_s\tred\tstopped\tstream\n' > "$o/mutants.tsv"
    printf '# mutant\tname\tin_run\tin_run_s\talone\talone_s\talone_wall_s\talone_rc\tstopped\tstream\n' > "$o/alone.tsv"
    t_mut=$(now); tried=0; kills=0
    while IFS=$'\t' read -r rank file line op <&4; do
        (( tried >= 20 || kills >= 4 )) && break
        awk -v t="$(since "$t_mut")" 'BEGIN { exit !(t > 2100) }' && break
        tried=$((tried + 1)); m="m$tried"
        [[ $pkgdir == . ]] && rel=$file || rel="$pkgdir/$file"
        $py -I "$in/mutate.py" apply "$pkg" "$file" "$line" "$op" > "$o/$m.diff" 2>&1 || { git_ -C "$dir" checkout -q -- "$rel"; continue; }
        capped 900 "$o/$m.build.log" swift build --package-path "$pkg" "${st[@]}" --build-tests
        if (( rc != 0 )); then
            printf '%s\t%s\t%s\t%s\t%s\tbuild-failed\t%s\n' "$m" "$rank" "$file" "$line" "$op" "$took" >> "$o/mutants.tsv"
            rm -f "$o/$m.build.log"; git_ -C "$dir" checkout -q -- "$rel"; continue
        fi
        mb=$took
        test_ "$pkg" "$o/$m.log" "$o/$m.jsonl" "$regex" 900
        mt=$took mstop=$stopped msrc=$src
        $py -I "$in/durations.py" "$o/$m.jsonl" "$o/props.tsv" > "$o/$m.tsv" 2>/dev/null
        # Red: failed or unfinished, not red in the green run; unfinished first, then the longest.
        red=$(awk -F'\t' 'FILENAME == ARGV[1] { g[$1] = 1; next } ($2 == "failed" || $2 == "running") && !($1 in g) {
                print ($2 == "running" ? 0 : 1) "\t" $3 "\t" $1 "\t" $2 }' "$o/green-red.txt" "$o/$m.tsv" \
              | sort -t$'\t' -k1,1n -k2,2gr | awk -F'\t' '!seen[$3]++ { print $3 "\t" $4 "\t" $2 }')
        nred=$(printf '%s' "$red" | grep -c . || true)
        if (( nred == 0 )); then
            if (( mstop )); then mres=stopped; else mres=survived; fi
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t0\t%s\t%s\n' "$m" "$rank" "$file" "$line" "$op" "$mres" "$mb" "$mt" "$mstop" "$msrc" >> "$o/mutants.tsv"
            (( mstop )) || rm -f "$o/$m.jsonl" "$o/$m.log"
            git_ -C "$dir" checkout -q -- "$rel"; continue
        fi
        kills=$((kills + 1))
        printf '%s\t%s\t%s\t%s\t%s\tred\t%s\t%s\t%s\t%s\t%s\n' "$m" "$rank" "$file" "$line" "$op" "$mb" "$mt" "$nred" "$mstop" "$msrc" >> "$o/mutants.tsv"
        echo "  $m ($file:$line $op): $nred red in ${mt} s"
        k=0
        while IFS=$'\t' read -r name instatus ins <&5; do
            k=$((k + 1)); (( k > 3 )) && break
            test_ "$pkg" "$o/$m.alone.$name.log" "$o/$m.alone.$name.jsonl" "[./]$name\\(" 300
            arc=$rc awall=$took astop=$stopped asrc=$src
            res=$($py -I "$in/durations.py" "$o/$m.alone.$name.jsonl" 2>/dev/null \
                  | awk -F'\t' -v n="$name" '$1 == n && ($3 + 0 > best || !found) { best = $3 + 0; s = $2; found = 1 }
                      END { if (found) printf "%s\t%.3f", s, best; else printf "none\t" }')
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$m" "$name" "$instatus" "$ins" "$res" "$awall" "$arc" "$astop" "$asrc" >> "$o/alone.tsv"
            echo "    alone $name: $res (wall $awall s)"
        done 5<<< "$red"
        git_ -C "$dir" checkout -q -- "$rel"
    done 4< "$o/sites.tsv"

    # revid: the mutant whose alone run took longest (a stopped alone run counts as its wall time).
    best=$(awk -F'\t' '!/^#/ { s = ($9 == 1) ? $7 : $6; if (s != "") print s "\t" $1 }' "$o/alone.tsv" \
           | sort -t$'\t' -k1,1gr | head -1 | cut -f2)
    revid_res=none
    if [[ -n $best ]]; then
        read -r _ rank file line op _ < <(awk -F'\t' -v m="$best" '$1 == m' "$o/mutants.tsv")
        rr="$pkgs/$slug-revid"; rm -rf "$rr"; mkdir -p "$rr"
        git_ -C "$dir" archive HEAD | tar -x -C "$rr"
        [[ $pkgdir == . ]] && rel=$file || rel="$pkgdir/$file"
        ( cd "$rr" && git_ init -q -b main && $py -I "$in/mutate.py" apply "$rr/$pkgdir" "$file" "$line" "$op" > /dev/null \
            && git_ add -A && GIT_AUTHOR_DATE=2025-01-01T12:00:00Z GIT_COMMITTER_DATE=2025-01-01T12:00:00Z git_ commit -q -m "base: mutant $best" \
            && git_ -C "$dir" show "HEAD:$rel" > "$rr/$rel" && git_ add -A \
            && GIT_AUTHOR_DATE=2025-01-01T12:01:00Z GIT_COMMITTER_DATE=2025-01-01T12:01:00Z git_ commit -q -m "head: the sha" )
        before=$(ls "$arms")
        ( cd "$rr" && exec "$revid" pr --package-path "$rr/$pkgdir" --base HEAD~1 --head HEAD --format json \
            --config "$config" --keep-workspaces ) > "$o/revid.json" 2> "$o/revid.stderr" &
        pid=$!; waited=0; t0=$(now)
        while kill -0 "$pid" 2>/dev/null; do
            sleep 5; waited=$((waited + 5))
            if (( waited == 3600 )); then kill -TERM $(tree "$pid") 2>/dev/null
            elif (( waited == 3615 )); then kill -KILL $(tree "$pid") 2>/dev/null; fi
        done
        wait "$pid"; rrc=$?
        revid_res="$best exit=$rrc wall=$(since "$t0")"
        echo "  revid on $best: exit $rrc"
        after=$(ls "$arms")
        r=$(comm -13 <(echo "$before" | sort) <(echo "$after" | sort) | head -1)
        if [[ -n $r ]]; then
            for d in "$arms/$r"/R*/runs/*; do
                [[ -d $d ]] || continue
                arm=$(basename "$(dirname "$(dirname "$d")")"); n=$(basename "$d")
                mkdir -p "$o/revid-streams/$arm/runs/$n"
                for f in events.jsonl console.txt; do [[ -f $d/$f ]] && cp "$d/$f" "$o/revid-streams/$arm/runs/$n/"; done
            done
            rm -rf "${arms:?}/$r"
        fi
        rm -rf "$rr"
    fi
    nmut=$(grep -vc '^#' "$o/mutants.tsv" || true)
    printf '%s\tbuilt\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$slug" "$build_s" "$nprops" "$nsites" "$spb" "$green_s" \
        "$green_red" "$nmut" "$kills" "$revid_res" >> "$out/packages.tsv"
    rm -rf "$dir"
done 3< "$in/$list"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
echo "left: $(ls "$arms" | wc -l | tr -d ' ') run directories"
