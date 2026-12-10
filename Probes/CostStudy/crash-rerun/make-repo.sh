#!/bin/zsh
# make-repo.sh CLONE SHA TEST_TARGET DEST [PLACEMENT [SECONDS]]
#
# A two-commit local repository for the crash-rerun probe (EX-9, SW-19): the committed tree of
# CLONE at SHA (exported with git archive, so the clone is never touched) as the base commit, and a
# head commit that adds one Swift Testing test calling fatalError to Tests/TEST_TARGET.
# PLACEMENT is where the test sorts among revid's pending tests (RunReading sorts by TestKey's
# description, `Module.Suite/name()`, so a suite's tests come before the module's free functions):
#   free  (default) a free function `revidCrashProbe()`: sorts after every suite test of the module;
#   first           `AAACrashProbeTests/traps()`: sorts before the module's other suites;
#   pass            the control: a free function `revidCrashProbe()` that passes (no crash, no rerun);
#   delay SECONDS   a free function `revidCrashProbe()` that, in an unfiltered run only (no `--filter` among
#                   the test process's arguments: revid's full run), sleeps SECONDS (`Task.sleep(nanoseconds:)`,
#                   macOS 10.15) and then traps, so the trap fires part way through the target's run or after
#                   it (#19's mid and late traps; crash-vm.sh picks SECONDS from the control's run). Reruns,
#                   selection runs and repeats pass `--filter`, so there it traps at once and adds no sleep.
# Prints "base=<sha> head=<sha>". Author, committer and dates are fixed, so the same input gives
# the same commit IDs.
set -euo pipefail
clone=$1 sha=$2 target=$3 dest=$4 placement=${5:-free} seconds=${6:-}
if [[ $placement == delay ]]; then
  [[ $seconds == <->(|.<->) ]] || { print -u2 "delay needs SECONDS (a decimal number)"; exit 2 }
  nanoseconds=$(printf %.0f $(( seconds * 1e9 )))
fi

rm -rf "$dest"; mkdir -p "$dest"
git -C "$clone" archive "$sha" | tar -x -C "$dest"
[[ -d $dest/Tests/$target ]] || { print -u2 "no test target directory Tests/$target"; exit 2 }

export GIT_AUTHOR_NAME=probe GIT_AUTHOR_EMAIL=probe@example.invalid
export GIT_COMMITTER_NAME=probe GIT_COMMITTER_EMAIL=probe@example.invalid
export GIT_AUTHOR_DATE='2026-12-01T00:00:00Z' GIT_COMMITTER_DATE='2026-12-01T00:00:00Z'
cd "$dest"
git init -q -b main
git add -A
git commit -q -m "base: $(basename "$clone") at $sha"
base=$(git rev-parse HEAD)

case $placement in
  free) cat > "Tests/$target/RevidCrashProbeTests.swift" <<'EOF'
import Testing

// Planted by Probes/CostStudy/crash-rerun: traps the whole Swift Testing process (EX-9, SW-19).
@Test func revidCrashProbe() {
    fatalError("planted crash (revid crash-rerun probe)")
}
EOF
  ;;
  first) cat > "Tests/$target/RevidCrashProbeTests.swift" <<'EOF'
import Testing

// Planted by Probes/CostStudy/crash-rerun: traps the whole Swift Testing process (EX-9, SW-19).
@Suite struct AAACrashProbeTests {
    @Test func traps() {
        fatalError("planted crash (revid crash-rerun probe)")
    }
}
EOF
  ;;
  pass) cat > "Tests/$target/RevidCrashProbeTests.swift" <<'EOF'
import Testing

// Planted by Probes/CostStudy/crash-rerun: the control, the same new test without the trap.
@Test func revidCrashProbe() {
    #expect(Bool(true))
}
EOF
  ;;
  delay) cat > "Tests/$target/RevidCrashProbeTests.swift" <<EOF
import Testing

// Planted by Probes/CostStudy/crash-rerun: in an unfiltered run sleeps $seconds s, then traps the whole Swift
// Testing process (EX-9, SW-19); filtered runs (reruns, selections, repeats) trap at once.
@Test func revidCrashProbe() async throws {
    if !CommandLine.arguments.contains(where: { \$0 == "--filter" || \$0.hasPrefix("--filter=") }) {
        try await Task.sleep(nanoseconds: $nanoseconds)
    }
    fatalError("planted crash (revid crash-rerun probe)")
}
EOF
  ;;
  *) print -u2 "placement is free, first, pass or delay"; exit 2 ;;
esac
export GIT_AUTHOR_DATE='2026-12-01T00:01:00Z' GIT_COMMITTER_DATE='2026-12-01T00:01:00Z'
git add -A
git commit -q -m "head: one Swift Testing test that traps ($placement${seconds:+ $seconds s})"
head=$(git rev-parse HEAD)
print "base=$base head=$head"
