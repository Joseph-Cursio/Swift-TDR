#!/bin/bash
# NFR-15's cost study in the Tart VM that builds the corpus (docs/corpus/vm-build.sh): building and testing a
# drawn PR runs third-party code, so it never runs on the host. The VM gets no credentials.
#
# Usage: Probes/CostStudy/nfr15/vm-run.sh <sample.tsv> <clones-dir> <results-dir>
#   sample.tsv   select.py's output (one PR per line)
#   results-dir  a new directory outside this repository; receives timings.tsv, meta.txt and <n>.json
# Environment: VM (default revid-corpus), CPUS (default 6), MEMORY_MB (default 10240).
#
# What crosses the boundary: in, read-only, this repository's HEAD as a git bundle, the sample and the
# clones; out, one directory whose files are copied only if each is a small regular file that parses
# (timings.tsv as tab-separated lines of six fields, meta.txt as text, <n>.json as JSON). The guest's
# console is filtered to printable ASCII.
set -euo pipefail

if [[ $# -ne 3 ]]; then
    echo "usage: $0 <sample.tsv> <clones-dir> <results-dir>" >&2
    exit 2
fi
sample=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
clones=$(cd "$2" && pwd)
results=$3
[[ -e $results ]] && { echo "error: $results exists; give a new directory" >&2; exit 2; }
VM=${VM:-revid-corpus}
CPUS=${CPUS:-6}
MEMORY_MB=${MEMORY_MB:-10240}
MAX_BYTES=$((8 * 1024 * 1024))

repo=$(git rev-parse --show-toplevel)
if [[ -n $(git -C "$repo" status --porcelain --untracked-files=no) ]]; then
    echo "error: the tracked tree has changes; the VM builds HEAD, so commit first" >&2
    exit 2
fi
head=$(git -C "$repo" rev-parse HEAD)
command -v tart >/dev/null || { echo "error: tart is not installed" >&2; exit 2; }

lock="${TMPDIR:-/tmp}/revid-vm-$VM.lock"
mkdir "$lock" 2>/dev/null || { echo "error: another run holds $lock" >&2; exit 2; }
stage=$(mktemp -d "${TMPDIR:-/tmp}/revid-nfr15-stage.XXXXXX")
started=0
vm_pid=
cleanup() {
    if [[ $started == 1 ]]; then
        tart stop "$VM" >/dev/null 2>&1 || true
        wait "$vm_pid" 2>/dev/null || true
    fi
    rm -rf "$stage"
    rmdir "$lock" 2>/dev/null || true
}
trap cleanup EXIT

mkdir "$stage/in" "$stage/out"
git -C "$repo" bundle create "$stage/in/revid.bundle" HEAD 2>/dev/null
cp "$sample" "$stage/in/sample.tsv"
cp "$repo/Probes/CostStudy/nfr15/guest.sh" "$stage/in/guest.sh"
cat > "$stage/in/start.sh" <<'GUEST'
#!/bin/bash
set -euo pipefail
head=$1
in="/Volumes/My Shared Files/in"
out="/Volumes/My Shared Files/out"
work="$HOME/revid"
mkdir -p "$work"
if [[ ! -d $work/Swift-TDR/.git ]]; then
    git -c advice.detachedHead=false clone -q "$in/revid.bundle" "$work/Swift-TDR"
fi
cd "$work/Swift-TDR"
git fetch -q "$in/revid.bundle" HEAD
git checkout -q -f --detach "$head"
rsync -a --delete "/Volumes/My Shared Files/clones/" "$work/clones/"
swift build -c release --product revid 2>&1 | tail -1
{
    echo "revid_commit $head"
    echo "revid_binary_sha256 $(shasum -a 256 .build/release/revid | cut -d' ' -f1)"
    echo "guest_sh_sha256 $(shasum -a 256 "$in/guest.sh" | cut -d' ' -f1)"
    echo "sample_sha256 $(shasum -a 256 "$in/sample.tsv" | cut -d' ' -f1)"
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "xcode $(xcodebuild -version | head -1)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/meta.txt"
status=0
/bin/bash "$in/guest.sh" "$work/Swift-TDR" "$work/clones" "$out" < "$in/sample.tsv" || status=$?
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
exit $status
GUEST

tart set "$VM" --cpu "$CPUS" --memory "$MEMORY_MB"
tart run --no-graphics --no-clipboard --dir=in:"$stage/in":ro --dir=out:"$stage/out" --dir=clones:"$clones":ro "$VM" &
vm_pid=$!
started=1
echo "waiting for $VM to boot"
ready=0
for _ in $(seq 1 120); do
    kill -0 "$vm_pid" 2>/dev/null || { echo "error: tart run exited before the VM was ready" >&2; exit 2; }
    if tart exec "$VM" /bin/test -f "/Volumes/My Shared Files/in/start.sh" >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep 5
done
[[ $ready == 1 ]] || { echo "error: $VM was not ready after 10 minutes" >&2; exit 2; }

status=0
set +e
tart exec "$VM" /bin/bash "/Volumes/My Shared Files/in/start.sh" "$head" 2>&1 | LC_ALL=C tr -cd '\11\12\40-\176'
status=${PIPESTATUS[0]}
set -e

mkdir -p "$results"
copied=0
for source in "$stage/out"/*; do
    [[ -e $source || -L $source ]] || continue
    name=$(basename "$source")
    if [[ ! $name =~ ^([0-9]+\.json|timings\.tsv|meta\.txt)$ ]]; then
        echo "warning: skipped unexpected guest file $name" >&2
        continue
    fi
    if [[ -L $source || ! -f $source || $(stat -f %l "$source") != 1 || $(stat -f %z "$source") -gt $MAX_BYTES ]]; then
        echo "error: the guest's $name is not a small regular file; skipped" >&2
        continue
    fi
    taken="$results/$name"
    cp -P "$source" "$taken"
    if ! python3 -I - "$taken" <<'PY'
import json, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
if path.endswith(".json"):
    json.loads(text)
elif path.endswith(".tsv"):
    for line in text.splitlines():
        if len(line.split("\t")) != 6:
            sys.exit("timings.tsv: a line without six fields")
PY
    then
        rm -f "$taken"
        echo "error: the guest's $name does not parse; removed" >&2
        continue
    fi
    copied=$((copied + 1))
done
echo "copied $copied files into $results"
exit "$status"
