#!/bin/bash
# Runs `corpus build` for one draw inside a Tart macOS VM (E107's safety note: building a drawn PR runs
# third-party manifests, plugins, macros and tests, so it never runs on an account that holds
# credentials). The VM gets no SSH keys, no gh login and no keychain.
#
# Usage: docs/corpus/vm-build.sh <draw> <clones-dir> [corpus build options, e.g. --open or --only ...]
# Environment: IMAGE (default ghcr.io/cirruslabs/macos-golden-gate-xcode:27, macOS 27 + Xcode 27.0),
#              VM (default revid-corpus), CPUS (default 6), MEMORY_MB (default 10240).
#
# What crosses the boundary:
# - In, read-only: this repository's HEAD as a git bundle, the host's current build records for the
#   draw (build.json, build-timing.json, sheet.tsv) and ledger.json, and the clones. The host's records
#   are the source of truth: the guest replaces its own with them before every run, so an interrupted
#   build resumes where `corpus build` left off whichever VM ran it. A record the host does not have is
#   removed in the guest too, even when HEAD tracks it: deleting build.json and build-timing.json on the
#   host rebuilds the draw from scratch.
# - Out, read-write: one directory the guest writes its records into. The host never follows anything
#   in it: each file must be a regular file (no symlink, one link, under a size cap), must parse, and
#   ledger.json may differ from the host's only in this draw's opening fields. Only then is it copied
#   into the repository.
# The guest's output is filtered to printable ASCII before it reaches the terminal.
#
# The tracked tree must be clean apart from the draw's build records and ledger.json, because the VM
# builds HEAD: commit the copied-back records whenever you like, before or after the next run.
set -euo pipefail

if [[ $# -lt 2 ]]; then
    echo "usage: $0 <draw> <clones-dir> [corpus build options]" >&2
    exit 2
fi
draw=$1
[[ $draw =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "error: bad draw name: $draw" >&2; exit 2; }
clones=$(cd "$2" && pwd)
shift 2

IMAGE=${IMAGE:-ghcr.io/cirruslabs/macos-golden-gate-xcode:27}
VM=${VM:-revid-corpus}
CPUS=${CPUS:-6}
MEMORY_MB=${MEMORY_MB:-10240}
MAX_BYTES=$((64 * 1024 * 1024))

repo=$(git rev-parse --show-toplevel)
draws_rel="docs/corpus/draws/$draw"
draws="$repo/$draws_rel"
outputs=("$draws_rel/build.json" "$draws_rel/build-timing.json" "$draws_rel/sheet.tsv" "docs/corpus/ledger.json")
[[ -f $draws/draw.json ]] || { echo "error: no draw named $draw" >&2; exit 2; }
dirty=$(git -C "$repo" status --porcelain --untracked-files=no -- . "${outputs[@]/#/:!}")
if [[ -n $dirty ]]; then
    echo "error: the tracked tree has changes besides the draw's build records; the VM builds HEAD, so commit first:" >&2
    echo "$dirty" >&2
    exit 2
fi
for input in "$draws_rel/draw.json" "$draws_rel/screen.json" docs/corpus/ledger.json; do
    git -C "$repo" ls-files --error-unmatch "$input" >/dev/null 2>&1 \
        || { echo "error: $input is not committed" >&2; exit 2; }
done
head=$(git -C "$repo" rev-parse HEAD)
command -v tart >/dev/null || { echo "error: tart is not installed" >&2; exit 2; }

lock="${TMPDIR:-/tmp}/td-review-vm-$VM.lock"
mkdir "$lock" 2>/dev/null || { echo "error: another run holds $lock" >&2; exit 2; }
stage=$(mktemp -d "${TMPDIR:-/tmp}/td-review-vm-stage.XXXXXX")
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

if tart list --source local --format json | python3 -I -c '
import json, sys
name = sys.argv[1]
sys.exit(0 if any(vm.get("Name") == name and vm.get("State") == "running" for vm in json.load(sys.stdin)) else 1)
' "$VM"; then
    echo "error: $VM is already running; stop it (tart stop $VM) or set VM=" >&2
    exit 2
fi

mkdir "$stage/in" "$stage/out"
git -C "$repo" bundle create "$stage/in/td-review.bundle" HEAD 2>/dev/null
for file in build.json build-timing.json sheet.tsv; do
    [[ -f $draws/$file ]] && cp "$draws/$file" "$stage/in/$file"
done
cp "$repo/docs/corpus/ledger.json" "$stage/in/ledger.json"

cat > "$stage/in/guest.sh" <<'GUEST'
#!/bin/bash
# Runs inside the VM as admin. Arguments: <head sha> <draw> [corpus build options].
set -euo pipefail
head=$1; draw=$2; shift 2
in="/Volumes/My Shared Files/in"
out="/Volumes/My Shared Files/out"
work="$HOME/revid"
records="docs/corpus/draws/$draw"
mkdir -p "$work"
if [[ ! -d $work/Swift-TDR/.git ]]; then
    git -c advice.detachedHead=false clone -q "$in/td-review.bundle" "$work/Swift-TDR"
fi
cd "$work/Swift-TDR"
git fetch -q "$in/td-review.bundle" HEAD
git checkout -q -f --detach "$head"
git clean -q -f -d -x -- docs/corpus
for file in build.json build-timing.json sheet.tsv; do
    if [[ -f $in/$file ]]; then cp "$in/$file" "$records/$file"; else rm -f "$records/$file"; fi
done
cp "$in/ledger.json" docs/corpus/ledger.json
echo "guest: macOS $(sw_vers -productVersion), $(xcodebuild -version | head -1), $(swift --version 2>&1 | head -1)"
rsync -a --delete "/Volumes/My Shared Files/clones/" "$work/clones/"
swift build -c release 2>&1 | tail -1
status=0
.build/release/corpus build --draw "$draw" --clones "$work/clones" --td-review .build/release/td-review "$@" || status=$?
for file in build.json build-timing.json sheet.tsv; do
    if [[ -f $records/$file ]]; then cp "$records/$file" "$out/$file"; fi
done
cp docs/corpus/ledger.json "$out/ledger.json"
exit $status
GUEST

tart set "$VM" --cpu "$CPUS" --memory "$MEMORY_MB" 2>/dev/null || {
    echo "cloning $IMAGE as $VM (the first run downloads the image)"
    tart clone "$IMAGE" "$VM"
    tart set "$VM" --cpu "$CPUS" --memory "$MEMORY_MB"
}

tart run --no-graphics --no-clipboard --dir=in:"$stage/in":ro --dir=out:"$stage/out" --dir=clones:"$clones":ro "$VM" &
vm_pid=$!
started=1

echo "waiting for $VM to boot"
ready=0
for _ in $(seq 1 120); do
    if ! kill -0 "$vm_pid" 2>/dev/null; then
        echo "error: tart run exited before the VM was ready" >&2
        exit 2
    fi
    if tart exec "$VM" /bin/test -f "/Volumes/My Shared Files/in/guest.sh" >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep 5
done
[[ $ready == 1 ]] || { echo "error: $VM was not ready after 10 minutes" >&2; exit 2; }

status=0
set +e
tart exec "$VM" /bin/bash "/Volumes/My Shared Files/in/guest.sh" "$head" "$draw" "$@" 2>&1 \
    | LC_ALL=C tr -cd '\11\12\40-\176'
status=${PIPESTATUS[0]}
set -e

# Takes one file from the guest's output directory into a host temporary file, refusing anything but a
# small regular file. Prints the temporary path; returns 1 when the file is absent, 2 when refused.
take() {
    local source="$stage/out/$1" taken
    [[ -e $source || -L $source ]] || return 1
    if [[ -L $source || ! -f $source || $(stat -f %l "$source") != 1 || $(stat -f %z "$source") -gt $MAX_BYTES ]]; then
        echo "error: the guest's $1 is not a small regular file; nothing copied" >&2
        return 2
    fi
    taken=$(mktemp "$stage/take.XXXXXX")
    cp -P "$source" "$taken"
    echo "$taken"
}

validate() {
    python3 -I - "$@" <<'PY'
import json, sys
kind, path, draw = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(path, encoding="utf-8").read()
if kind == "build.json" or kind == "build-timing.json":
    document = json.loads(text)
    if document.get("name") != draw:
        sys.exit(f"{kind} names another draw")
elif kind == "sheet.tsv":
    header = open(sys.argv[4], encoding="utf-8").readline()
    if not text.startswith(header):
        sys.exit("sheet.tsv's header differs from the committed one")
elif kind == "ledger.json":
    host = json.load(open(sys.argv[4], encoding="utf-8"))
    guest = json.loads(text)
    def strip(ledger):
        ledger = json.loads(json.dumps(ledger))
        for entry in ledger.get("draws", ledger.get("entries", [])):
            if entry.get("name") == draw:
                for key in [k for k in entry if k.startswith("opened")]:
                    del entry[key]
        return ledger
    if strip(host) != strip(guest):
        sys.exit("ledger.json changed beyond this draw's opening")
PY
}

copied=()
for file in build.json build-timing.json sheet.tsv ledger.json; do
    taken_status=0
    taken=$(take "$file") || taken_status=$?
    if [[ $taken_status == 1 ]]; then
        continue
    elif [[ $taken_status != 0 ]]; then
        exit 2
    fi
    case $file in
        sheet.tsv) validate "$file" "$taken" "$draw" "$draws/sheet.tsv" || exit 2 ;;
        ledger.json) validate "$file" "$taken" "$draw" "$repo/docs/corpus/ledger.json" || exit 2 ;;
        *) validate "$file" "$taken" "$draw" || exit 2 ;;
    esac
    if [[ $file == ledger.json ]]; then
        target="$repo/docs/corpus/ledger.json"
    else
        target="$draws/$file"
    fi
    if ! cmp -s "$taken" "$target" 2>/dev/null; then
        mv "$taken" "$target"
        copied+=("$file")
    else
        rm -f "$taken"
    fi
done
if [[ ${#copied[@]} -gt 0 ]]; then
    echo "copied back: ${copied[*]}"
fi
exit "$status"
