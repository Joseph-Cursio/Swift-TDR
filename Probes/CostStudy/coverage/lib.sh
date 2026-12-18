# Shared helpers for the coverage cost probes (SM-8, SW-22, SW-23, WL-2). Sourced by zsh scripts.
# Every timed step appends one tab-separated line to $TIMINGS:
#   label <TAB> step <TAB> seconds <TAB> exit <TAB> load1-before <TAB> load1-after
zmodload zsh/datetime

: ${TIMINGS:?set TIMINGS to the timings file}

load1() { sysctl -n vm.loadavg | awk '{print $2}' }

# timed LABEL STEP LOG -- command...   (runs in the current directory, output to LOG)
# With STEP_CAP set (seconds), the command's process tree is stopped after STEP_CAP seconds (exit 124), and a
# test step (its name holds "test", or held-spm / held-direct) after QUIET seconds in which neither LOG nor any file
# under a swiftpm-test-output directory below $W (src/ left out: Swift Testing's live event streams, E110) changed
# (exit 125). Like revid's watchdog (E110) but without its process-churn signal (E16) or E111's pool.
timed() {
  local label=$1 step=$2 log=$3; shift 4
  local before=$(load1)
  local t0=$EPOCHREALTIME t1 ec
  if [[ -n ${STEP_CAP:-} ]]; then
    local quiet=0
    [[ $step == *test* || $step == held-spm || $step == held-direct ]] && quiet=${QUIET:-0}
    rm -f "$log.stopped"
    "$@" > "$log" 2>&1 < /dev/null &
    local pid=$!
    watch_step $pid "$log" $quiet "${W:-}" &
    local dog=$!
    wait $pid; ec=$?; t1=$EPOCHREALTIME
    # A stopped step's dog still has its KILL round to send (its process tree may outlive the top process).
    [[ -f $log.stopped ]] || kill $dog 2>/dev/null
    wait $dog 2>/dev/null
    if [[ -f $log.stopped ]]; then ec=$(<"$log.stopped"); rm -f "$log.stopped"; fi
  else
    "$@" > "$log" 2>&1; ec=$?; t1=$EPOCHREALTIME
  fi
  local after=$(load1)
  printf '%s\t%s\t%.3f\t%d\t%s\t%s\n' "$label" "$step" $(( t1 - t0 )) $ec "$before" "$after" >> "$TIMINGS"
  return $ec
}

process_tree() { local p; print -r -- $1; for p in $(pgrep -P $1); do process_tree $p; done }

# watch_step PID LOG QUIET DIR: timed's watchdog (above).
watch_step() {
  local pid=$1 log=$2 quiet=$3 dir=$4 start=$SECONDS last=$SECONDS state= fresh why victims
  while sleep 2; do
    if (( quiet > 0 )); then
      fresh=$( { stat -f '%m %z' "$log"
        [[ -n $dir ]] && find "$dir" -path "$dir/src" -prune -o -type f -path '*swiftpm-test-output*' \
          -exec stat -f '%m %z %N' {} + ; } 2>/dev/null | cksum)
      [[ $fresh != "$state" ]] && { state=$fresh; last=$SECONDS; }
    fi
    why=
    (( SECONDS - start >= STEP_CAP )) && why=124
    (( quiet > 0 && SECONDS - last >= quiet )) && why=125
    [[ -z $why ]] && continue
    victims=($(process_tree $pid)); print -r -- $why > "$log.stopped"
    kill -TERM $victims 2>/dev/null; sleep 10; kill -KILL $victims $(process_tree $pid) 2>/dev/null
    return
  done
}

# export_tree REPO SHA DEST: a fresh copy of a committed tree (fresh modification times, as revid's export).
export_tree() {
  rm -rf "$3"; mkdir -p "$3"
  git -C "$1" archive "$2" | tar -x -C "$3"
}

# The test process environment revid gives (SwiftDeterminismControls.testEnvironment): only what finds
# the toolchain, a fresh HOME / CFFIXED_USER_HOME / TMPDIR, and the pinned controls. Extra NAME=VALUE
# pairs may follow (LLVM_PROFILE_FILE). TEST_LC_ALL is the pinned locale (default en_US_POSIX, revid's pin when
# the study first ran; C since E105). With KEYCHAIN=1 the fresh home first gets its own empty default keychain,
# E109's five commands, inside the timed step as in revid: in the VM only, never on a host.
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
  local base=(env -i PATH="${PATH:-/usr/bin:/bin:/usr/sbin:/sbin}" "${pass[@]}"
    HOME="$dir/home" CFFIXED_USER_HOME="$dir/home" TMPDIR="$dir/tmp/"
    SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL="${TEST_LC_ALL:-en_US_POSIX}")
  if [[ ${KEYCHAIN:-0} == 1 ]]; then
    local k="$dir/home/Library/Keychains/revid-test.keychain-db"
    mkdir -p "$dir/home/Library/Keychains" "$dir/home/Library/Preferences"
    "${base[@]}" security create-keychain -p "" "$k"
    "${base[@]}" security set-keychain-settings "$k"
    "${base[@]}" security unlock-keychain -p "" "$k"
    "${base[@]}" security list-keychains -d user -s "$k"
    "${base[@]}" security default-keychain -d user -s "$k"
  fi
  "${base[@]}" "${extra[@]}" "$@"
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
