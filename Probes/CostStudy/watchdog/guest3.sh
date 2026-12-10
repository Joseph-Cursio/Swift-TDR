#!/bin/bash
# Guest only (vm.sh, round 3): why the E110 revid still left #291's protobuf and serialization tests UNATTRIBUTED.
# Argument: the revid commit (unused but passed by vm.sh). Debug build of the head, then, with no watchdog:
#   rest-together-events.jsonl, rest-together-console.txt   the 18 tests R00 left UNATTRIBUTED, one `swift test`
#   rest-alone-<n>-events.jsonl, rest-alone-<n>-console.txt  each of them alone, in key order (rest-alone.txt names n)
#   timings3.tsv                                             step, seconds, exit status, load before
# Event streams are written in the guest and copied out.
set -uo pipefail
out="/Volumes/My Shared Files/out"
cap=${CAP:-3600}
clone="$HOME/revid/clones/816358583" head=147b847bbaa7da44cb14b76d80d20e698215124a

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
load1() { sysctl -n vm.loadavg | awk '{print $2}'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
capped() {
    local cap=$1 log=$2; shift 2
    local marker="$log.capped"; rm -f "$marker"
    "$@" > "$log" 2>&1 &
    local pid=$!
    ( sleep "$cap"; victims=$(tree "$pid"); touch "$marker"; kill -TERM $victims; sleep 30; kill -KILL $victims $(tree "$pid") ) > /dev/null 2>&1 &
    local watchdog=$!
    wait "$pid"; local status=$? ended; ended=$(now)
    if [[ -e $marker ]]; then wait "$watchdog" 2>/dev/null; status=124; rm -f "$marker"
    else kill "$watchdog" 2>/dev/null; wait "$watchdog" 2>/dev/null; fi
    echo "$status $ended"
}
timed() {
    local step=$1 cap=$2 log=$3; shift 3
    local before t0 result
    before=$(load1); t0=$(now)
    result=$(capped "$cap" "$log" "$@")
    printf '%s\t%.3f\t%s\t%s\n' "$step" "$(echo "${result#* } - $t0" | bc)" "${result% *}" "$before" >> "$out/timings3.tsv"
}
settle() { local waited=0; while (( waited < 180 )) && awk -v l="$(load1)" 'BEGIN { exit !(l >= 3) }'; do sleep 10; waited=$((waited + 10)); done; }

tests=(
    'ApplicationProtobufTests\.PirConversionTests/processedDatabaseWithParameters\('
    'ApplicationProtobufTests\.PnnsConversionTests/query\('
    'ApplicationProtobufTests\.PnnsConversionTests/serializedCiphertextMatrix\('
    'ApplicationProtobufTests\.PnnsConversionTests/serializedPlaintextMatrix\('
    'ApplicationProtobufTests\.PnnsConversionTests/serializedProcessedDatabase\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/ciphertextSerialization\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/encryptionParameters\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/evalPlaintextSerializationWithVariableModuliCount\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/evaluationKey\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/galoisKey\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/plaintextSerialization\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/relinearizationKey\('
    'HomomorphicEncryptionProtobufTests\.ConversionTests/secretKey\('
    'HomomorphicEncryptionTests\.SerializationTests/ciphertextSerialization\('
    'HomomorphicEncryptionTests\.SerializationTests/evalPlaintextSerializationWithVariableModuliCount\('
    'HomomorphicEncryptionTests\.SerializationTests/evaluationKey\('
    'HomomorphicEncryptionTests\.SerializationTests/plaintextSerialization\('
    'HomomorphicEncryptionTests\.SerializationTests/secretKey\('
)

: > "$out/timings3.tsv"; : > "$out/rest-alone.txt"
pkg="$HOME/wd/pkg"; rm -rf "$HOME/wd"; mkdir -p "$pkg"
git -C "$clone" archive "$head" | tar -x -C "$pkg"
cd "$pkg"
swift package resolve > "$HOME/wd/resolve.log" 2>&1
timed debug-build 3600 "$HOME/wd/debug-build.log" swift build --build-tests --build-system swiftbuild
tail -3 "$HOME/wd/debug-build.log"

run() {
    local name=$1 filter=$2
    settle
    timed "$name" "$cap" "$out/$name-console.txt" swift test --skip-build --build-system swiftbuild --disable-xctest \
        --filter "$filter" --event-stream-output-path "$HOME/wd/$name-events.jsonl" --event-stream-version 6.4
    cp "$HOME/wd/$name-events.jsonl" "$out/" 2>/dev/null
}
together=$(IFS='|'; echo "${tests[*]}")
run rest-together "$together"
n=0
for test in "${tests[@]}"; do
    n=$((n + 1))
    printf '%s\t%s\n' "$n" "$test" >> "$out/rest-alone.txt"
    run "rest-alone-$n" "$test"
done
cd "$HOME"; rm -rf "$HOME/wd"
cat "$out/timings3.tsv"
