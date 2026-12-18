#!/bin/bash
# Either guest (the Linux chroot or the macOS corpus VM), never the host: `revid pr` at Tier 2 on each PR of the
# sample, one at a time, or on the named ones (labels). This builds and runs third-party code.
#
# Usage: guest.sh <in> <work> <clones> <round> [label ...]
#   <in>      read-only: revid.bundle (`git bundle create revid.bundle HEAD`), sample.tsv (select.py's output)
#   <work>    the guest's own directory: Swift-TDR (revid, built from the bundle), repos/, out/<round>/
#   <clones>  read-only: the corpus clones, one directory per repository database id
# Each PR writes out/<round>/<label>.json (the report), <label>.err (revid's stderr), <label>.pins-base and
# <label>.pins-head (the Package.resolved its two production workspaces built with, when there was one) and a line to
# log.tsv: label, exit status, seconds, revid commit. LIMIT (default 2400) stops a run after that many seconds (status
# 124). A round directory that already has a log is refused unless labels are given; a labelled rerun appends, and a
# reader takes each label's last line. meta.txt gets one block per invocation.
set -uo pipefail
in=$1 work=$2 clones=$3 round=$4; shift 4
limit=${LIMIT:-2400}
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}" GIT_TERMINAL_PROMPT=0
arms="${TMPDIR%/}/revid-arms"
out=$work/out/$round
if [ $# -eq 0 ] && [ -e "$out/log.tsv" ]; then echo "$out already has a log: name the labels to rerun"; exit 2; fi
mkdir -p "$work/repos" "$out" || exit 1
cd "$work" || exit 1

if [ ! -d Swift-TDR ]; then git clone -q "$in/revid.bundle" Swift-TDR || exit 1; fi
(cd Swift-TDR && git fetch -q "$in/revid.bundle" HEAD && git checkout -q --detach FETCH_HEAD) || exit 1
revid=$work/Swift-TDR/.build/release/revid
config=$work/Swift-TDR/docs/corpus/revid.yml
rm -f "$revid"
(cd Swift-TDR && swift build -c release --product revid > "$out/revid-build.log" 2>&1) ||
    { tail -20 "$out/revid-build.log"; echo "revid did not build"; exit 1; }
# The binary is the checkout's: its rule table is the committed one (as corpus build checks).
"$revid" rules | cmp -s - Swift-TDR/docs/rules.md || { echo "revid rules differ from docs/rules.md"; exit 1; }
commit=$(git -C Swift-TDR rev-parse HEAD)

sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
shas() { if command -v sha256sum >/dev/null; then sha256sum | cut -d' ' -f1; else shasum -a 256 | cut -d' ' -f1; fi; }
{
    echo "invocation $(date -u +%Y-%m-%dT%H:%M:%SZ) labels: ${*:-all}"
    echo "revid_commit $commit"
    echo "revid_version $("$revid" --version 2>&1 | head -1)"
    echo "revid_binary_sha256 $(sha "$revid")"
    echo "guest.sh_sha256 $(sha "$0")"
    echo "sample_sha256 $(sha "$in/sample.tsv")"
    echo "uname $(uname -srm)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "git $(git --version)"
    echo "cpus $( (nproc || sysctl -n hw.ncpu) 2>/dev/null)"
    if [ -r /proc/meminfo ]; then echo "memory $(awk '/^MemTotal/ {print $2, $3}' /proc/meminfo)"
    else echo "memory $(sysctl -n hw.memsize) bytes"; fi
    if [ -r /etc/os-release ]; then echo "os $(. /etc/os-release; echo "$PRETTY_NAME")"; fi
    if command -v dpkg-query >/dev/null; then
        echo "dpkg_sha256 $(dpkg-query -W -f '${Package} ${Version}\n' | LC_ALL=C sort | shas)"
        echo "dpkg $(dpkg-query -W -f '${Package}=${Version} ' libc6 libcurl4t64 libxml2 libicu74 libssl3t64 2>/dev/null)"
    fi
    if command -v sw_vers >/dev/null; then
        echo "macos $(sw_vers -productVersion) $(sw_vers -buildVersion)"
        echo "xcode $(xcodebuild -version 2>&1 | tr '\n' ' ')"
        echo "sdk $(xcrun --sdk macosx --show-sdk-version 2>&1) $(xcrun --sdk macosx --show-sdk-path 2>&1)"
    fi
    for v in LANG LC_ALL TMPDIR DEVELOPER_DIR PATH HOME; do echo "env $v=${!v-<unset>}"; done
    echo "limit $limit"
} >> "$out/meta.txt"

# Runs the command with a time limit: TERM at the limit (revid then stops what it started), KILL 30 s later.
limited() {
    "$@" &
    local pid=$! status
    (
        trap 'kill "$nap" 2>/dev/null; exit 0' TERM
        sleep "$limit" & nap=$!; wait "$nap"
        touch "$out/.limit-$pid"; kill -TERM "$pid" 2>/dev/null
        sleep 30 & nap=$!; wait "$nap"
        kill -KILL "$pid" 2>/dev/null
    ) &
    local dog=$!
    wait "$pid"; status=$?
    kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
    if [ -e "$out/.limit-$pid" ]; then rm -f "$out/.limit-$pid"; status=124; fi
    return "$status"
}

# A fresh repository that borrows the clone's objects (alternates: some landed heads are on no ref, and the clone
# stays read-only), checked out at the head.
prepare() {
    local clone=$1 repo=$2 base=$3 head=$4
    rm -rf "${repo:?}"
    git init -q "$repo" && echo "$clones/$clone/.git/objects" > "$repo/.git/objects/info/alternates" || return 1
    git -C "$repo" cat-file -e "$base^{commit}" && git -C "$repo" cat-file -e "$head^{commit}" || return 1
    git -C "$repo" -c advice.detachedHead=false checkout -q --detach -f "$head"
}

# macOS only: Foundation's temporary directory and UserDefaults are the account's (E15), where on Linux they follow
# the fresh home and TMPDIR revid gives each test process. So no PR reads what an earlier one left, the preference
# domains and temporary entries a PR added (outside com.apple.*) go after it, listed in <label>.reset. What one run's
# arms share stays: that is revid's behaviour on macOS.
darwin=0; [ "$(uname -s)" = Darwin ] && darwin=1
prefs=$HOME/Library/Preferences
listing() { ls -A "$1" 2>/dev/null | LC_ALL=C sort; }
before() { [ $darwin = 1 ] || return 0; listing "$prefs" > "$work/.prefs"; listing "$TMPDIR" > "$work/.tmp"; }
reset_state() {
    [ $darwin = 1 ] || return 0
    local f
    listing "$prefs" | LC_ALL=C comm -13 "$work/.prefs" - | while IFS= read -r f; do
        case $f in com.apple.*|ByHost|.*) continue ;; esac
        defaults delete "${f%.plist}" > /dev/null 2>&1; rm -f "${prefs:?}/$f"; echo "preferences $f"
    done
    listing "$TMPDIR" | LC_ALL=C comm -13 "$work/.tmp" - | while IFS= read -r f; do
        case $f in com.apple.*|.*|revid-arms) continue ;; esac
        rm -rf "${TMPDIR:?}/$f"; echo "tmp $f"
    done
}

sed 1d "$in/sample.tsv" | while IFS=$'\t' read -r id clone base head cutoff label _; do
    if [ $# -gt 0 ]; then case " $* " in *" $label "*) ;; *) continue ;; esac; fi
    repo=$work/repos/$label
    rm -f "$out/$label".*
    if ! prepare "$clone" "$repo" "$base" "$head" > "$out/$label.err" 2>&1 < /dev/null; then
        printf '%s\tprepare-failed\t0\t%s\n' "$label" "$commit" >> "$out/log.tsv"; continue
    fi
    rm -rf "${arms:?}"; before
    start=$(date +%s); status=0
    limited "$revid" pr --package-path "$repo" --base "$base" --head "$head" --tier 2 --format json \
        --resolution-cutoff "$cutoff" --config "$config" --keep-workspaces \
        > "$out/$label.json" 2> "$out/$label.err" < /dev/null || status=$?
    seconds=$(($(date +%s) - start))
    for side in base head; do
        pins=$(ls -d "$arms"/*/"$side"/workspace/Package.resolved 2>/dev/null | head -1)
        if [ -n "$pins" ]; then cp "$pins" "$out/$label.pins-$side"; fi
    done
    rm -rf "${arms:?}" "${repo:?}"
    reset_state > "$out/$label.reset" < /dev/null
    printf '%s\t%s\t%s\t%s\n' "$label" "$status" "$seconds" "$commit" >> "$out/log.tsv"
    echo "$id $label exit $status ${seconds}s"
done
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
