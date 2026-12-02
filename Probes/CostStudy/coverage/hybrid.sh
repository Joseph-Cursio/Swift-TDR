#!/bin/zsh
# (b) One hybrid arm (WL-2), plain or instrumented, replicated outside revid the way SwiftMatrixPipeline
# builds it: export the production revision, resolve, the pure arm's first build, then the overlay
# (SW-8: each root the report's `overlay.swapped` lists is deleted and rewritten from the other
# revision), the bundles deleted (SwiftWorkspace.deleteBundles), an incremental `swift build
# --build-tests`, and the hybrid's selection run (EX-2) on both channels with revid's filters.
#
# usage: hybrid.sh REPO REPORT ARM PRODUCTION_SHA TESTS_SHA LABEL plain|cov WORKROOT [Package.resolved]
#
# Steps timed: resolve, pure-build, swap, hybrid-build, hybrid-test-st / hybrid-test-xc; cov adds
# merge and export as in arm.sh. The test runs of cov use LLVM_PROFILE_FILE=<dir>/%p.profraw.
set -u
here=${0:A:h}
source $here/lib.sh

repo=$1 report=$2 arm=$3 prod=$4 tests=$5 label=$6 variant=$7 root=$8 resolved=${9:-}
W=$root/$label-$arm-$variant
L=$W/logs
export_tree "$repo" "$prod" "$W/src"
mkdir -p "$L"
cd "$W/src"
if [[ -n $resolved && ! -f Package.resolved && -f $resolved ]]; then cp "$resolved" Package.resolved; fi
cov=()
[[ $variant == cov ]] && cov=(--enable-code-coverage)
tag="$label/$arm/$variant"

print -r -- "$(uptime)" > "$L/uptime-before.txt"
timed "$tag" resolve "$L/resolve.log" -- swift package resolve
timed "$tag" pure-build "$L/pure-build.log" -- swift build --build-tests "${BUILD_FLAGS[@]}" "${cov[@]}"
bin=$(swift build --show-bin-path "${BUILD_FLAGS[@]}" "${cov[@]}" 2>/dev/null | tail -1)

swapped=("${(@f)$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
a=next(x for x in d["header"]["arms"] if x["arm"]==sys.argv[2])
print("\n".join((a.get("overlay") or {}).get("swapped") or []))' "$report" "$arm")}")
print -l -- "${swapped[@]}" > "$L/swapped.txt"
swap() {
  for r in "${swapped[@]}"; do
    rm -rf "$r"
    if git -C "$repo" cat-file -e "$tests:$r" 2>/dev/null; then
      git -C "$repo" archive "$tests" -- "$r" | tar -x -C .
    fi
  done
}
timed "$tag" swap "$L/swap.log" -- swap
find "$bin" -maxdepth 1 -name '*.xctest' -exec rm -rf {} +
timed "$tag" hybrid-build "$L/hybrid-build.log" -- swift build --build-tests "${BUILD_FLAGS[@]}" "${cov[@]}"

counts=$(python3 -I $here/selection_filters.py "$report" "$arm" "$W/filters")
print -r -- "$counts" > "$L/selection-counts.txt"
st=$(<"$W/filters/st.txt") xc=$(<"$W/filters/xc.txt")
envs=()
[[ $variant == cov ]] && { mkdir -p "$W/prof"; envs=("LLVM_PROFILE_FILE=$W/prof/%p.profraw"); }
if [[ -n $st ]]; then
  timed "$tag" hybrid-test-st "$L/hybrid-test-st.log" -- test_env "$W/run-st" "${envs[@]}" -- \
    swift test "${TEST_FLAGS[@]}" --disable-xctest --event-stream-output-path "$W/run-st/events.jsonl" \
    --event-stream-version 6.4 --filter "$st"
fi
if [[ -n $xc ]]; then
  timed "$tag" hybrid-test-xc "$L/hybrid-test-xc.log" -- test_env "$W/run-xc" "${envs[@]}" -- \
    swift test "${TEST_FLAGS[@]}" --parallel --disable-swift-testing --xunit-output "$W/run-xc/xunit.xml" \
    --filter "$xc"
fi
if [[ $variant == cov ]]; then
  profraws=("$W"/prof/*.profraw(N))
  print -r -- ${#profraws} > "$L/profraw-count.txt"
  objects=("${(@f)$(test_objects "$bin")}")
  timed "$tag" merge "$L/merge.log" -- xcrun llvm-profdata merge -sparse "${profraws[@]}" -o "$W/merged.profdata"
  timed "$tag" export "$L/export.log" -- zsh -c 'xcrun llvm-cov export -format=text -instr-profile "$1" \
      -ignore-filename-regex="/(\.build|Tests)/" "${@:3}" > "$2"' _ "$W/merged.profdata" "$W/coverage.json" \
      "${(@f)$(cov_object_args "${objects[@]}")}"
fi
print -r -- "$(uptime)" > "$L/uptime-after.txt"
