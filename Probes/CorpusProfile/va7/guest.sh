#!/bin/bash
# In a guest only (run.sh's Linux container or the Tart macOS VM), never on the host: this builds and tests drawn PRs.
# For each named PR of the sample:
#   1. `revid pr` at tier $TIER with EX-10's cutoff, for each side's pins and, at tier 2, the report (skipped at tier 0
#      when both sides commit a Package.resolved: it would only run, and rerun, their tests);
#   2. `revid classify`, for the changed production paths (IN-6);
#   3. per side, one instrumented build and one run of each test channel, as revid's pure arm runs them;
#   4. llvm-cov's line counts of the changed production files.
# Writes to $OUT: <label>.paths.json, <label>.diff, <label>.<side>.lcov, <label>.report.json, and one line per step to
# log.tsv: label, side, step, exit status, seconds. Usage: IN=<dir> OUT=<dir> guest.sh <label ...>
set -uo pipefail
IN=${IN:?} OUT=${OUT:?} TIER=${TIER:-0}
export GIT_TERMINAL_PROMPT=0
os=$(uname -s)
work=${HOME:?}/va7
export TMPDIR="${work:?}/tmp"
mkdir -p "$OUT" "$TMPDIR"
revid=$work/Swift-TDR/.build/release/revid

# macOS has no timeout(1): stop the process group after the given seconds, exit 124.
# SwiftPM starts each test process in a process group of its own, which a stop would miss: it would go on running and
# write its counts into the next run's folder. So the descendants are listed before the stop and killed after it.
limited() {
    perl -e 'my $s = shift; my $p = fork; if (!$p) { setpgrp(0, 0); exec @ARGV or exit 127 }
        sub tree { my %c; for (split /\n/, `ps -Ao pid=,ppid=`) { my ($k, $q) = split; push @{$c{$q}}, $k }
            my @t = @_; for (my $i = 0; $i < @t; $i++) { push @t, @{$c{$t[$i]} || []} } @t }
        $SIG{ALRM} = sub { my @t = tree($p); kill "TERM", -$p; sleep 10; kill "KILL", -$p, @t; exit 124 }; alarm $s; waitpid $p, 0;
        exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@"
}
# %c keeps the counts of a process that crashes or is stopped. Linux needs a compiler flag for it, so there such a
# process leaves an empty profile. Either way the tests after it did not run, so the crash is logged (`crashed`).
# revid's scratch folder is Foundation's temporary folder, which on macOS does not follow TMPDIR.
if [ "$os" = Darwin ]; then
    llvm="xcrun "; continuous='%c%p'; arms=$(getconf DARWIN_USER_TEMP_DIR); arms=${arms%/}/revid-arms
else
    llvm=""; continuous='%p'; arms=${work:?}/tmp/revid-arms
fi

if [ ! -x "$revid" ]; then
    git -c advice.detachedHead=false clone -q "$IN/revid.bundle" "$work/Swift-TDR" || exit 1
    (cd "$work/Swift-TDR" && swift build -c release --product revid > "$OUT/revid-build.log" 2>&1) \
        || { tail -20 "$OUT/revid-build.log"; exit 1; }
fi
"$revid" rules | cmp -s - "$work/Swift-TDR/docs/rules.md" || { echo "revid rules differ from docs/rules.md"; exit 1; }
{
    echo "revid_commit $(git -C "$work/Swift-TDR" rev-parse HEAD)"
    echo "swift $(swift --version 2>&1 | grep -m1 'Swift version')"
    echo "os $(uname -srm)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ) tier $TIER"
} >> "$OUT/meta.txt"

step() { # label side step seconds command...: runs it with the limit, logs it, returns its status
    local label=$1 side=$2 name=$3 seconds=$4 start status=0; shift 4
    start=$(date +%s)
    limited "$seconds" "$@" > "$work/$name.log" 2>&1 < /dev/null || status=$?
    printf '%s\t%s\t%s\t%s\t%s\n' "$label" "$side" "$name" "$status" "$(($(date +%s) - start))" >> "$OUT/log.tsv"
    [ "$status" = 0 ] || { grep -aE '(error|fatal): ' "$work/$name.log" | cut -c1-300 | head -20; echo ...
        tail -c 3000 "$work/$name.log"; } > "$OUT/$label.$side.$name.tail"
    return "$status"
}

# The environment of revid's test processes (SwiftDeterminismControls.testEnvironment, E105, E109).
test_run() { # home-dir profile-pattern command...
    local home=$1 profile=$2; shift 2
    mkdir -p "$home/home" "$home/tmp"
    local clean=(env -i "PATH=$PATH" "HOME=$home/home" "CFFIXED_USER_HOME=$home/home" "TMPDIR=$home/tmp/"
        "USER=${USER:-tester}" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=C)
    [ -n "${DEVELOPER_DIR:-}" ] && clean+=("DEVELOPER_DIR=$DEVELOPER_DIR")
    if [ "$(uname -s)" = Darwin ]; then
        local keys="$home/home/Library/Keychains"; mkdir -p "$keys" "$home/home/Library/Preferences"
        "${clean[@]}" security create-keychain -p "" "$keys/t.keychain-db"
        "${clean[@]}" security set-keychain-settings "$keys/t.keychain-db"
        "${clean[@]}" security unlock-keychain -p "" "$keys/t.keychain-db"
        "${clean[@]}" security list-keychains -d user -s "$keys/t.keychain-db"
        "${clean[@]}" security default-keychain -d user -s "$keys/t.keychain-db"
    fi
    "${clean[@]}" "LLVM_PROFILE_FILE=$profile" "$@"
}
export -f test_run

side_run() { # label side commit
    local label=$1 side=$2 commit=$3 tree="${work:?}/tree" path stem
    rm -rf "${work:?}/tree" "${work:?}/prof" "${work:?}/run"
    mkdir -p "$tree" "$work/prof" "$work/run"
    # As revid exports a tree: `git archive` would leave out export-ignore paths.
    rm -f "${work:?}/index"
    GIT_INDEX_FILE="$work/index" git -C "$work/repo" read-tree "$commit"
    GIT_INDEX_FILE="$work/index" git -C "$work/repo" checkout-index -a -f --prefix="$tree/"
    cd "$tree" || return
    local pinned=yes
    [ -f Package.resolved ] || { [ -f "$work/pins-$side" ] && cp "$work/pins-$side" Package.resolved; } || pinned=no
    step "$label" "$side" build 3600 swift build --build-tests --build-system swiftbuild --enable-code-coverage || return
    # Dependencies were resolved here, without EX-10's cutoff.
    [ "$pinned" = no ] && [ -f Package.resolved ] && printf '%s\t%s\tno-pins\t1\t0\n' "$label" "$side" >> "$OUT/log.tsv"
    step "$label" "$side" swift-testing 1800 bash -c 'test_run "$@"' _ "$work/run/st" "$work/prof/st-$continuous.profraw" \
        swift test --skip-build --build-system swiftbuild --disable-xctest
    step "$label" "$side" xctest 1800 bash -c 'test_run "$@"' _ "$work/run/xc" "$work/prof/xc-%4m.profraw" \
        swift test --skip-build --build-system swiftbuild --parallel --disable-swift-testing
    if grep -q 'unexpected signal' "$work/swift-testing.log" "$work/xctest.log" || [ -n "$(find "$work/prof" -name '*.profraw' -size 0)" ]; then
        printf '%s\t%s\tcrashed\t1\t0\n' "$label" "$side" >> "$OUT/log.tsv"
    fi
    find "$work/prof" -name '*.profraw' -size +0c > "$work/profiles"
    [ -s "$work/profiles" ] || { printf '%s\t%s\tno-profile\t1\t0\n' "$label" "$side" >> "$OUT/log.tsv"; return; }
    step "$label" "$side" merge 900 ${llvm}llvm-profdata merge -sparse -failure-mode=all -f "$work/profiles" \
        -o "$work/merged.profdata" || return
    # Every test bundle, and the object files of the changed sources: code that no test links is in no bundle.
    # On Linux a bundle is `<target>.so` beside its `<target>-test-runner`.
    find .build/out/Products -type f \( -path '*.xctest/Contents/MacOS/*' -o -name '*-test-runner' \) \
        | sed 's/-test-runner$/.so/' > "$work/bundles"
    [ -s "$work/bundles" ] || { printf '%s\t%s\tno-bundle\t1\t0\n' "$label" "$side" >> "$OUT/log.tsv"; return; }
    : > "$work/objects"; : > "$work/sources"
    python3 -I -c 'import json, sys
for path in json.load(open(sys.argv[1])): print(path)' "$OUT/$label.paths.json" | while IFS= read -r path; do
        [ -f "$path" ] || continue
        echo "$tree/$path" >> "$work/sources"
        stem=$(basename "$path"); stem=${stem%.*}
        find .build/out/Intermediates.noindex -type f -name "$stem.o" >> "$work/objects"
    done
    [ -s "$work/sources" ] || { : > "$OUT/$label.$side.lcov"; return; }
    python3 -I - "$work" <<'PY'
import sys
work = sys.argv[1]
read = lambda name: open(f"{work}/{name}", encoding="utf-8").read().splitlines()
quote = lambda text: '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'
for name, chosen in (("all", sorted(read("bundles")) + sorted(set(read("objects")))), ("bundles", sorted(read("bundles")))):
    lines = [quote(chosen[0])] + [f"-object {quote(o)}" for o in chosen[1:]] + ["-sources"] + [quote(s) for s in read("sources")]
    open(f"{work}/{name}.args", "w", encoding="utf-8").write("\n".join(lines))
PY
    for scope in all bundles; do
        step "$label" "$side" "export-$scope" 900 bash -c \
            "${llvm}llvm-cov export -format=lcov -instr-profile '$work/merged.profdata' '@$work/$scope.args' > '$work/$scope.lcov'"
        sed "s|^SF:$tree/|SF:|" "$work/$scope.lcov" | grep -E '^(SF|DA):' > "$OUT/$label.$side.$scope.lcov"
    done
}

for label in "$@"; do
    IFS=$'\t' read -r _ id base head cutoff _ < <(awk -F'\t' -v l="$label" '$1 == l' "$IN/sample.tsv")
    [ -n "${id:-}" ] || { echo "no $label in the sample"; continue; }
    grep -qxF "$label" "$OUT/done.txt" 2>/dev/null && continue
    cd "$work" || exit 1
    rm -rf "${work:?}/repo" "${arms:?}"
    rm -f "${work:?}/pins-base" "${work:?}/pins-head"
    if ! { git init -q repo && git -C repo fetch -q "https://github.com/${id%#*}" "$base" "$head" "refs/pull/${id#*#}/head" \
        && git -C repo -c advice.detachedHead=false checkout -q --detach -f "$head"; } > "$work/fetch.log" 2>&1 < /dev/null; then
        printf '%s\t-\tfetch\t1\t0\n' "$label" >> "$OUT/log.tsv"; echo "$label fetch failed"; continue
    fi
    begun=$(date +%s)
    if [ "$TIER" = 0 ] && git -C repo cat-file -e "$base:Package.resolved" 2>/dev/null \
        && git -C repo cat-file -e "$head:Package.resolved" 2>/dev/null; then
        printf '%s\t-\trevid-skipped\t0\t0\n' "$label" >> "$OUT/log.tsv"
    else
        step "$label" - revid 5400 bash -c '"$@" > "$0"' "$OUT/$label.report.json" "$revid" pr --package-path repo \
            --base "$base" --head "$head" --tier "$TIER" --format json --resolution-cutoff "$cutoff" \
            --config Swift-TDR/docs/corpus/revid.yml --keep-workspaces
    fi
    for side in base head; do
        pins=$(find "$arms" -path "*/$side/workspace/Package.resolved" -not -path '*/.build/*' 2>/dev/null | head -1)
        [ -n "$pins" ] && cp "$pins" "$work/pins-$side"
    done
    rm -rf "${arms:?}"
    "$revid" classify --package-path repo --base "$base" --head "$head" --format json \
        --config Swift-TDR/docs/corpus/revid.yml 2> "$OUT/$label.classify.err" | python3 -I -c 'import json, sys
changed = json.load(sys.stdin)["result"]["changedPaths"]
print(json.dumps(sorted(c["path"] for c in changed if c["pathClass"] == "production")))' > "$OUT/$label.paths.json"
    python3 -I -c 'import json, sys
sys.stdout.write("".join(p + "\0" for p in json.load(open(sys.argv[1]))))' "$OUT/$label.paths.json" \
        | xargs -0 git -C repo -c core.quotePath=false diff --no-ext-diff --no-textconv --no-renames -U0 "$base" "$head" -- \
        > "$OUT/$label.diff"
    for side in base head; do side_run "$label" "$side" "${!side}"; cd "$work" || exit 1; done
    echo "$label" >> "$OUT/done.txt"
    echo "$label $(($(date +%s) - begun))s $(awk -F'\t' -v l="$label" '$1 == l && $4 != 0 {printf "%s/%s=%s ", $2, $3, $4}' \
        "$OUT/log.tsv")free $(df -h / | awk 'END {print $4}')"
    rm -rf "${work:?}/repo" "${work:?}/tree" "${work:?}/prof" "${work:?}/run"
done
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$OUT/meta.txt"
