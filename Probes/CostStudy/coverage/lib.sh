# Shared helpers for the coverage cost probes (SM-8, SW-22, SW-23, WL-2). Sourced by zsh scripts.
# Every timed step appends one tab-separated line to $TIMINGS:
#   label <TAB> step <TAB> seconds <TAB> exit <TAB> load1-before <TAB> load1-after
zmodload zsh/datetime

: ${TIMINGS:?set TIMINGS to the timings file}

load1() { sysctl -n vm.loadavg | awk '{print $2}' }

# timed LABEL STEP LOG -- command...   (runs in the current directory, output to LOG)
timed() {
  local label=$1 step=$2 log=$3; shift 4
  local before=$(load1)
  local t0=$EPOCHREALTIME
  "$@" > "$log" 2>&1
  local ec=$?
  local t1=$EPOCHREALTIME
  local after=$(load1)
  printf '%s\t%s\t%.3f\t%d\t%s\t%s\n' "$label" "$step" $(( t1 - t0 )) $ec "$before" "$after" >> "$TIMINGS"
  return $ec
}

# export_tree REPO SHA DEST: a fresh copy of a committed tree (fresh modification times, as revid's export).
export_tree() {
  rm -rf "$3"; mkdir -p "$3"
  git -C "$1" archive "$2" | tar -x -C "$3"
}

# The test process environment revid gives (SwiftDeterminismControls.testEnvironment): only what finds
# the toolchain, a fresh HOME / CFFIXED_USER_HOME / TMPDIR, and the pinned controls. Extra NAME=VALUE
# pairs may follow (LLVM_PROFILE_FILE).
# test_env DIR [NAME=VALUE...] -- command...
test_env() {
  local dir=$1; shift
  local extra=()
  while [[ $1 != -- ]]; do extra+=("$1"); shift; done; shift
  mkdir -p "$dir/home" "$dir/tmp"
  local pass=()
  for n in DEVELOPER_DIR TOOLCHAINS SDKROOT USER LOGNAME; do
    [[ -n ${(P)n-} ]] && pass+=("$n=${(P)n}")
  done
  env -i PATH="${PATH:-/usr/bin:/bin:/usr/sbin:/sbin}" "${pass[@]}" \
    HOME="$dir/home" CFFIXED_USER_HOME="$dir/home" TMPDIR="$dir/tmp/" \
    SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=en_US_POSIX "${extra[@]}" "$@"
}

BUILD_FLAGS=(--build-system swiftbuild --no-color-diagnostics)   # SwiftWorkspace.build
TEST_FLAGS=(--skip-build --build-system swiftbuild)               # SwiftArmRunner.swiftTest

# Which channels revid would run: Swift Testing when a test file imports Testing, XCTest when one
# imports XCTest (revid decides from its inventory; this is the cheap approximation).
has_swift_testing() { grep -rqlE '^import Testing|^@testable import Testing' Tests 2>/dev/null }
has_xctest() { grep -rqlE '^import XCTest' Tests 2>/dev/null }

# Mach-O objects with coverage mapping: every test bundle's executable.
test_objects() {
  local bin=$1
  find "$bin" -path '*.xctest/Contents/MacOS/*' -type f -perm -u+x 2>/dev/null | sort
}

# llvm-cov wants the first object positionally and the rest as -object.
cov_object_args() {
  local first=1
  for o in "$@"; do
    if (( first )); then print -r -- "$o"; first=0; else print -r -- "-object"; print -r -- "$o"; fi
  done
}
