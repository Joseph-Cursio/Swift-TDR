#!/bin/bash
# Host-safe (this directory's own StreamGrow package): what revid's watchdog can see of a Swift Testing run
# under `--build-system swiftbuild`, revid's build system (E16). Every second while `swift test` runs it prints
#   - the lines in the `--event-stream-output-path` file (revid's channel file, one of E16's activity paths),
#   - the bytes in the console log (the other),
#   - the lines in SwiftPM's per-target streams under the run's own TMPDIR
#     ($TMPDIR/swiftpm-test-output-.XXXXXX/event-stream-N-<target>.jsonl),
#   - the testing helpers' pids (each test target is one helper, run one after another).
# Usage: Probes/CostStudy/watchdog/stream-grow.sh [work-dir]   (default: a new mktemp directory)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${1:-$(mktemp -d)}
rm -rf "$work/pkg" "$work/tmp"; mkdir -p "$work/tmp"
cp -R "$here/StreamGrow" "$work/pkg"
cd "$work/pkg"
swift build --build-tests --build-system swiftbuild 2>&1 | tail -1
channel="$work/events.jsonl" console="$work/console.txt"; rm -f "$channel" "$console"
TMPDIR="$work/tmp/" swift test --skip-build --build-system swiftbuild --disable-xctest \
    --event-stream-output-path "$channel" --event-stream-version 6.4 > "$console" 2>&1 &
pid=$!
echo "second  channel-lines  console-bytes  per-target-stream-lines  helpers"
for second in $(seq 1 120); do
    lines=none; [[ -e $channel ]] && lines=$(wc -l < "$channel" | tr -d ' ')
    streams=$(find "$work/tmp" -path '*swiftpm-test-output-*' -name 'event-stream-*.jsonl' -exec cat {} + 2>/dev/null | wc -l | tr -d ' ')
    printf '%6d  %13s  %13s  %23s  %s\n' "$second" "$lines" "$(wc -c < "$console" | tr -d ' ')" "$streams" \
        "$(pgrep -f swiftpm-testing-helper | tr '\n' ' ')"
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
done
wait "$pid"; echo "swift test exit $?; channel lines at the end: $(wc -l < "$channel" | tr -d ' ')"
