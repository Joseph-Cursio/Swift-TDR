#!/bin/zsh
# (c) SW-23's held-coverage mode: what one instrumented run of one held test costs, with the
# instrumented build arm.sh left in place (build reused). K tests are taken evenly spaced from the
# workspace's `swift test list`. For each test:
#   held-test     revid's single-test invocation (SwiftArmRunner+Phases: one `--filter` per test; XCTest
#                 with --parallel), with LLVM_PROFILE_FILE=<dir>/%p.profraw (SW-22)
#   held-merge    llvm-profdata merge -sparse of that run's profiles
#   held-export   llvm-cov export -format=lcov restricted to the PR's changed production files (all a held
#                 test's record needs: whether it executes a changed hunk)
#   held-spm      the same test through `swift test --enable-code-coverage --filter` (SwiftPM merges and
#                 writes its whole-package JSON inside the step)
#   held-direct   the bundle run directly with LLVM_PROFILE_FILE, no `swift test` process (a lower bound):
#                 XCTest `xcrun xctest -XCTest Module.Class/test <bundle>`, Swift Testing
#                 `swiftpm-testing-helper --test-bundle-path <bundle executable> --testing-library swift-testing
#                 --filter <pattern>` with the platform frameworks on the dyld paths
#
# usage: held.sh WORKSPACE REPO BASE_SHA HEAD_SHA LABEL K
#   WORKSPACE is arm.sh's WORKROOT/LABEL-cov directory.
set -u
here=${0:A:h}
source $here/lib.sh

W=$1 repo=$2 base=$3 head=$4 label=$5 K=$6
L=$W/held
mkdir -p "$L"
cd "$W/src"
bin=$(<"$W/logs/bin-path.txt")
tag="$label/held"

# The PR's changed production Swift files that exist at head.
changed=("${(@f)$(git -C "$repo" diff --name-only "$base" "$head" -- '*.swift' | grep -vE '^Tests/|Tests?/|^Benchmarks/' \
  | while read -r f; do [[ -f $f ]] && print -r -- "$PWD/$f"; done)}")
changed=(${changed:#})
if (( ${#changed} == 0 )); then
  changed=("${(@f)$(find "$PWD/Sources" -name '*.swift' | sort)}")
  print -r -- "no changed production file; exporting every Sources file" > "$L/changed-note.txt"
fi
print -l -- "${changed[@]}" > "$L/changed-files.txt"

# Sorted: `swift test list`'s order can differ from one build to the next, and both rounds pick the same tests.
all=("${(@f)$(grep -E '^[A-Za-z_][A-Za-z0-9_]*\.' "$W/tests.txt" | LC_ALL=C sort -u)}")
n=${#all}
picked=()
for (( i = 0; i < K && i < n; i++ )); do picked+=("${all[$(( i * n / K + 1 ))]}"); done
print -l -- "${picked[@]}" > "$L/picked.txt"
objects=("${(@f)$(test_objects "$bin")}")
helper=${$(xcrun --find swift):h:h}/libexec/swift/pm/swiftpm-testing-helper
platform=$(xcode-select -p)/Platforms/MacOSX.platform/Developer

i=0
for t in "${picked[@]}"; do
  (( i++ ))
  P=$L/t$i
  mkdir -p "$P/prof"
  module=${t%%.*} rest=${t#*.}
  esc=$(python3 -I -c 'import re,sys; print(re.escape(sys.argv[1]))' "$rest")
  if [[ $t == *")" ]]; then
    channel=(--disable-xctest --event-stream-output-path "$P/events.jsonl" --event-stream-version 6.4)
    spmchannel=(--disable-xctest --event-stream-output-path "$P/spm-events.jsonl" --event-stream-version 6.4)
    filter="^${module}\\.${esc}"
    kind=st
  else
    channel=(--parallel --disable-swift-testing --xunit-output "$P/xunit.xml")
    spmchannel=(--parallel --disable-swift-testing --xunit-output "$P/spm-xunit.xml")
    filter="^${module}\\.${esc}\$"
    kind=xc
  fi
  print -r -- "$kind $t" > "$P/test.txt"
  timed "$tag/$kind" held-test "$P/test.log" -- test_env "$P/run" "LLVM_PROFILE_FILE=$P/prof/%p.profraw" -- \
    swift test "${TEST_FLAGS[@]}" "${channel[@]}" --filter "$filter"
  profraws=("$P"/prof/*.profraw(N))
  print -r -- ${#profraws} > "$P/profraw-count.txt"
  timed "$tag/$kind" held-merge "$P/merge.log" -- xcrun llvm-profdata merge -sparse "${profraws[@]}" -o "$P/t.profdata"
  timed "$tag/$kind" held-export "$P/export.log" -- zsh -c 'out=$1; prof=$2; shift 2
      objs=(); srcs=(); seen=0
      for a in "$@"; do if [[ $a == "--" ]]; then seen=1; elif (( seen )); then srcs+=("$a"); else objs+=("$a"); fi; done
      xcrun llvm-cov export -format=lcov -instr-profile "$prof" "${objs[@]}" -sources "${srcs[@]}" > "$out"' \
      _ "$P/t.lcov" "$P/t.profdata" "${(@f)$(cov_object_args "${objects[@]}")}" -- "${changed[@]}"
  # How many lines of the changed files this one test executed (sanity check that the record works).
  awk -F, '/^DA:/ && $2 > 0 { n++ } END { print n + 0 }' "$P/t.lcov" > "$P/executed-lines.txt"
  timed "$tag/$kind" held-spm "$P/spm.log" -- test_env "$P/run-spm" -- \
    swift test "${TEST_FLAGS[@]}" --enable-code-coverage "${spmchannel[@]}" --filter "$filter"
  if [[ $kind == st ]]; then
    # Swift Testing has no xctest tool: swiftpm-testing-helper is what `swift test` runs on macOS; it
    # needs the platform's frameworks on the dyld paths, as swift test sets them.
    mkdir -p "$P/dprof"
    timed "$tag/$kind" held-direct "$P/direct.log" -- test_env "$P/run-direct" \
      "DYLD_FRAMEWORK_PATH=$platform/Library/Frameworks" "DYLD_LIBRARY_PATH=$platform/usr/lib" \
      "LLVM_PROFILE_FILE=$P/dprof/%p.profraw" -- \
      "$helper" --test-bundle-path "$bin/$module.xctest/Contents/MacOS/$module" --testing-library swift-testing \
      --event-stream-output-path "$P/direct-events.jsonl" --event-stream-version 6.4 --filter "$filter"
  fi
  if [[ $kind == xc ]]; then
    # swiftbuild makes one bundle per test target, named after it.
    bundle=$bin/$module.xctest
    mkdir -p "$P/dprof"
    timed "$tag/$kind" held-direct "$P/direct.log" -- test_env "$P/run-direct" "LLVM_PROFILE_FILE=$P/dprof/%p.profraw" -- \
      xcrun xctest -XCTest "$t" "$bundle"
  fi
done
