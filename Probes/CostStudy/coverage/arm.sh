#!/bin/zsh
# (a) One pure arm, cold: export a committed tree, resolve, `swift build --build-tests`, then the test
# invocations revid makes (SwiftArmRunner: one Swift Testing run, one `--parallel` XCTest run), with or
# without coverage instrumentation.
#
# usage: arm.sh REPO SHA LABEL plain|cov WORKROOT [Package.resolved to reuse]
#
# cov adds `--enable-code-coverage` to the build and then measures two ways to collect the coverage:
#   test-st / test-xc       SW-22's way: the instrumented bundles run with LLVM_PROFILE_FILE=<dir>/%p.profraw
#                           (no SwiftPM coverage flag), then `merge` (llvm-profdata merge -sparse) and
#                           `export` (llvm-cov export, JSON with per-file segments, sources outside .build
#                           and Tests only)
#   spm-test-st / spm-test-xc  the same invocations with `swift test --enable-code-coverage`, which merges
#                           the profiles and writes its own JSON export inside the timed step
# Timings go to $TIMINGS (see lib.sh); logs and outputs stay in WORKROOT/LABEL-VARIANT.
set -u
here=${0:A:h}
source $here/lib.sh

repo=$1 sha=$2 label=$3 variant=$4 root=$5 resolved=${6:-}
W=$root/$label-$variant
L=$W/logs
export_tree "$repo" "$sha" "$W/src"
mkdir -p "$L"
cd "$W/src"
if [[ -n $resolved && ! -f Package.resolved && -f $resolved ]]; then cp "$resolved" Package.resolved; fi

cov=()
[[ $variant == cov ]] && cov=(--enable-code-coverage)
tag="$label/$variant"

print -r -- "$(uptime)" > "$L/uptime-before.txt"
timed "$tag" resolve "$L/resolve.log" -- swift package resolve
timed "$tag" build "$L/build.log" -- swift build --build-tests "${BUILD_FLAGS[@]}" "${cov[@]}"
bin=$(swift build --show-bin-path "${BUILD_FLAGS[@]}" "${cov[@]}" 2>/dev/null | tail -1)
print -r -- "$bin" > "$L/bin-path.txt"

channels() { # STEP-PREFIX EXTRA-ENV... --  extra swift-test flags
  local prefix=$1; shift
  local envs=()
  while [[ $1 != -- ]]; do envs+=("$1"); shift; done; shift
  if has_swift_testing; then
    timed "$tag" ${prefix}test-st "$L/${prefix}test-st.log" -- test_env "$W/run-${prefix}st" "${envs[@]}" -- \
      swift test "${TEST_FLAGS[@]}" "$@" --disable-xctest \
      --event-stream-output-path "$W/run-${prefix}st/events.jsonl" --event-stream-version 6.4
  fi
  if has_xctest; then
    timed "$tag" ${prefix}test-xc "$L/${prefix}test-xc.log" -- test_env "$W/run-${prefix}xc" "${envs[@]}" -- \
      swift test "${TEST_FLAGS[@]}" "$@" --parallel --disable-swift-testing \
      --xunit-output "$W/run-${prefix}xc/xunit.xml"
  fi
}

if [[ $variant == plain ]]; then
  channels "" --
else
  mkdir -p "$W/prof"
  channels "" "LLVM_PROFILE_FILE=$W/prof/%p.profraw" --
  profraws=("$W"/prof/*.profraw(N))
  print -r -- ${#profraws} > "$L/profraw-count.txt"
  objects=("${(@f)$(test_objects "$bin")}")
  print -l -- "${objects[@]}" > "$L/objects.txt"
  timed "$tag" merge "$L/merge.log" -- xcrun llvm-profdata merge -sparse "${profraws[@]}" -o "$W/merged.profdata"
  timed "$tag" export "$L/export.log" -- zsh -c 'xcrun llvm-cov export -format=text -instr-profile "$1" \
      -ignore-filename-regex="/(\.build|Tests)/" "${@:3}" > "$2"' _ "$W/merged.profdata" "$W/coverage.json" \
      "${(@f)$(cov_object_args "${objects[@]}")}"
  stat -f %z "$W/coverage.json" > "$L/export-bytes.txt" 2>/dev/null
  channels spm- -- --enable-code-coverage
  # The test list, for held-coverage sampling (held.sh); untimed.
  swift test list "${TEST_FLAGS[@]}" > "$W/tests.txt" 2> "$L/list.log"
fi
print -r -- "$(uptime)" > "$L/uptime-after.txt"
