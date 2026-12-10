#!/bin/bash
# excess.sh <revid commit>: what revid's workspace holds beyond NFR-19's reference build (#20). In the Tart
# VM revid-corpus only (run with Probes/EnvProbe/Keychain/vm.sh): building and testing a tuning-1 PR runs
# third-party code. <stage>/in holds this script, snapshot.py, excess.tsv (one cold-cache line) and
# revid.bundle; results land in <stage>/out. SwiftPM's caches are the guest's own, warm: the question is
# what is in the workspace, not where the dependencies come from.
#
# On the line's base revision, each snapshot of the whole workspace (tree and .build):
#   1. the reference, as reference.sh builds it (export, `swift package resolve`, `swift build --build-tests
#      --build-system swiftbuild --no-color-diagnostics`), at a path exactly as long as revid's workspace
#      ($TMPDIR/revid-xref/<UUID>/base/workspace against $TMPDIR/revid-arms/<UUID>/base/workspace), since
#      build outputs likely embed the package path: snapshot ref-built;
#   2. then, in the same directory, the two test invocations a pure arm runs (SwiftArmRunner: `swift test
#      --skip-build --build-system swiftbuild` with --disable-xctest and an event stream, then --parallel
#      --disable-swift-testing with an xUnit file), each under an environment built like
#      SwiftDeterminismControls.testEnvironment (PATH, DEVELOPER_DIR, TOOLCHAINS, SDKROOT, USER, LOGNAME; a
#      fresh HOME = CFFIXED_USER_HOME and TMPDIR per invocation; LC_ALL=C, TZ=UTC,
#      SWIFT_DETERMINISTIC_HASHING=1; docs/corpus/revid.yml pins nothing more; no test keychain): snapshot
#      ref-tested;
#   3. `revid pr --tier 2 --resolution-cutoff <day> --config docs/corpus/revid.yml --keep-workspaces`:
#      snapshot revid-base of the kept run's base/workspace;
# and compares them (snapshot.py): ref-built against ref-tested, ref-tested and ref-built against
# revid-base. The kept run and the reference directory are removed afterwards.
set -uo pipefail
# revid's run directory is under FileManager's temporary directory: TMPDIR, else the user's temp dir.
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1
work="$HOME/revid"
refroot="${TMPDIR%/}/revid-xref"   # as long as revid-arms
dir="$refroot/$(uuidgen)/base/workspace"
runs="$work/excess-runs"
arms="${TMPDIR%/}/revid-arms"
snap() { python3 -I "$in/snapshot.py" list "$1" "$out/$2.tsv"; echo "$2: $(du -sk "$1" | cut -f1) KiB"; }

cd "$work/Swift-TDR" || exit 1
git fetch -q "$in/revid.bundle" HEAD && git checkout -q -f --detach "$head" || exit 1
echo "== release build"
swift build -c release --product revid > "$out/revid-build.log" 2>&1 \
    || { echo "error: the release build failed" >&2; tail -20 "$out/revid-build.log"; exit 1; }
revid="$work/Swift-TDR/.build/release/revid"
config="$work/Swift-TDR/docs/corpus/revid.yml"
IFS=$'\t' read -r id clone base headc day < "$in/excess.tsv"
clone="$work/clones/$clone"
echo "== $id, base $base"

echo "== 1. reference build"
rm -rf "$refroot" "$runs"; mkdir -p "$dir"
GIT_INDEX_FILE=$dir.index git -C "$clone" read-tree --end-of-options "$base"
GIT_INDEX_FILE=$dir.index git -C "$clone" checkout-index --all --force --prefix="$dir/"
rm -f "$dir.index"
(cd "$dir" && swift package resolve) > "$out/ref-resolve.log" 2>&1
(cd "$dir" && swift build --build-tests --build-system swiftbuild --no-color-diagnostics) > "$out/ref-build.log" 2>&1
echo "build exit $?"
snap "$dir" ref-built; echo "  of which .build: $(du -sk "$dir/.build" | cut -f1) KiB"

echo "== 2. the pure arm's two test invocations, --skip-build, revid's test environment"
# tenv N: env -i arguments for invocation N, with its own fresh home and temporary directory.
tenv() {
    local r="$runs/$1"
    mkdir -p "$r/home" "$r/tmp"
    printf '%s\n' "PATH=$PATH" "HOME=$r/home" "CFFIXED_USER_HOME=$r/home" "TMPDIR=$r/tmp/" \
        LC_ALL=C TZ=UTC SWIFT_DETERMINISTIC_HASHING=1 "USER=$USER" "LOGNAME=${LOGNAME:-$USER}"
    local v
    for v in DEVELOPER_DIR TOOLCHAINS SDKROOT; do
        [[ -n ${!v:-} ]] && printf '%s\n' "$v=${!v}"
    done
}
IFS=$'\n'; env1=($(tenv 1)); env2=($(tenv 2)); unset IFS
(cd "$dir" && env -i "${env1[@]}" swift test --skip-build --build-system swiftbuild --disable-xctest \
    --event-stream-output-path "$runs/1/events.jsonl" --event-stream-version 6.4) > "$out/ref-test-st.log" 2>&1
echo "swift testing exit $?"
(cd "$dir" && env -i "${env2[@]}" swift test --skip-build --build-system swiftbuild --parallel \
    --disable-swift-testing --xunit-output "$runs/2/xunit.xml") > "$out/ref-test-xc.log" 2>&1
echo "xctest exit $?"
snap "$dir" ref-tested; echo "  of which .build: $(du -sk "$dir/.build" | cut -f1) KiB"

echo "== 3. revid pr --keep-workspaces"
before=$(ls "$arms" 2>/dev/null | sort)
"$revid" pr --package-path "$clone" --base "$base" --head "$headc" --tier 2 --resolution-cutoff "$day" \
    --config "$config" --format json --keep-workspaces > "$out/revid.json" 2> "$out/revid.stderr"
echo "revid exit $?"
run=""
for name in $(ls "$arms" 2>/dev/null | sort); do
    grep -qx "$name" <<< "$before" || run="$arms/$name"
done
if [[ -n $run && -d $run/base/workspace ]]; then
    snap "$run/base/workspace" revid-base; echo "  of which .build: $(du -sk "$run/base/workspace/.build" | cut -f1) KiB"
    echo "run directory top level:"; du -sk "$run"/* | sed "s|$run/||"
else
    echo "error: no kept run directory with base/workspace (run: '${run}')" >&2
fi

echo "== compare"
for pair in "ref-built ref-tested" "ref-tested revid-base" "ref-built revid-base"; do
    set -- $pair
    [[ -f $out/$1.tsv && -f $out/$2.tsv ]] || continue
    echo "---- $1 -> $2"
    python3 -I "$in/snapshot.py" compare "$out/$1.tsv" "$out/$2.tsv" | tee "$out/compare-$1-$2.txt" | head -70
done

[[ -n $run ]] && rm -rf "$run"
rm -rf "$refroot" "$runs"
echo "left: $(ls "$arms" 2>/dev/null | wc -l | tr -d ' ') run directories"
