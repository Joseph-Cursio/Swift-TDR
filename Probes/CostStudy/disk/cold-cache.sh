#!/bin/bash
# cold-cache.sh <revid commit> [list]: NFR-19 on a first run with an empty SwiftPM cache (#20). In the Tart VM
# revid-corpus only (run with Probes/EnvProbe/Keychain/vm.sh): the PRs are tuning-1's and building them
# runs third-party code. <stage>/in holds this script, sample.sh, reference.sh, the PR list (cold-cache.tsv
# unless [list] names another file there, e.g. cold-cache-2.tsv) and revid.bundle (this repository's HEAD);
# results land in <stage>/out.
#
# cold-cache.tsv holds three tuning-1 PRs with the most Package.resolved pins among those whose two sides
# build without compile repair (build.json `builds`), so reference.sh's plain builds complete;
# cold-cache-2.tsv the next two from other repositories, which bring NFR-19 to M0's 10.
# For each line (id, clone id, base, head, merge day), with SwiftPM's shared caches
# (~/Library/Caches/org.swift.swiftpm and ~/Library/org.swift.swiftpm) emptied before each step:
#   1. sample.sh: a tier-2 `revid pr` with the corpus build's cutoff and configuration (`--tier 2
#      --resolution-cutoff <merge day> --config docs/corpus/revid.yml`; the corpus build itself runs
#      --tier 0), sampling the run directory and the shared caches every 2 s;
#   2. reference.sh: both sides exported, resolved and cold-built on the guest's disk, at revid's
#      workspace path length under the same TMPDIR, as NFR-19's budget; its table and logs (written to
#      $work/disk-ref) are copied to out/;
#   and the caches' size after each step in out/caches.tsv (label, step, KiB).
# The implicit module cache (DARWIN_USER_CACHE_DIR/clang/ModuleCache) stays warm: it is not SwiftPM's.
# The guest's own caches are moved aside first and put back at the end (also after a failure, and at the
# next start if a stopped VM left them aside).
set -uo pipefail
# revid's run directory is under FileManager's temporary directory: TMPDIR, else the user's temp dir.
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1; list=${2:-cold-cache.tsv}
work="$HOME/revid"
ref="$work/disk-ref"
caches=("$HOME/Library/Caches/org.swift.swiftpm" "$HOME/Library/org.swift.swiftpm")
aside="$HOME/swiftpm-aside"

# Puts the guest's caches back. An entry goes back only into a missing destination (never nested inside a
# directory something recreated); anything left stays in $aside, and the next start retries.
restore() {
    local i
    for i in 0 1; do
        [[ -e $aside/$i ]] || continue
        rm -rf "${caches[$i]}"
        if [[ -e ${caches[$i]} ]]; then
            echo "warning: ${caches[$i]} still exists; the guest's cache stays in $aside/$i" >&2
            continue
        fi
        mv "$aside/$i" "${caches[$i]}"
        # Recreated between the check and the move: take the nested copy back out.
        [[ -e ${caches[$i]}/$i ]] && mv "${caches[$i]}/$i" "$aside/$i"
    done
    rmdir "$aside" 2>/dev/null
    rm -rf "$ref"
    return 0
}
empty() { rm -rf "${caches[@]}"; }
size() { du -sk "${caches[@]}" 2>/dev/null | awk '{s += $1} END {print s + 0}'; }

[[ -d $aside ]] && { echo "a stopped run left the caches aside; putting them back"; restore; }

cd "$work/Swift-TDR" || exit 1
git fetch -q "$in/revid.bundle" HEAD && git checkout -q -f --detach "$head" || exit 1
echo "== release build"
swift build -c release --product revid > "$out/revid-build.log" 2>&1 \
    || { echo "error: the release build failed" >&2; tail -20 "$out/revid-build.log"; exit 1; }
revid="$work/Swift-TDR/.build/release/revid"
config="$work/Swift-TDR/docs/corpus/revid.yml"
{
    echo "revid_commit $head"
    echo "list $list"
    echo "revid_binary_sha256 $(shasum -a 256 "$revid" | cut -d' ' -f1)"
    echo "guest $(sw_vers -productVersion) $(sw_vers -buildVersion)"
    echo "swift $(swift --version 2>&1 | head -1)"
    echo "cpus $(sysctl -n hw.ncpu) memory_bytes $(sysctl -n hw.memsize)"
    echo "guest caches before KiB $(size)"
    echo "started $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/meta.txt"

mkdir -p "$aside"
trap restore EXIT
for i in 0 1; do
    if [[ -e ${caches[$i]} ]]; then
        # Never go on to `empty` with a cache that is not aside: that would delete the guest's own.
        mv "${caches[$i]}" "$aside/$i" || { echo "error: could not move ${caches[$i]} aside" >&2; exit 1; }
    fi
done
: > "$out/caches.tsv"
rm -f "$out/runs.tsv"
rm -rf "$out/reference"; mkdir -p "$out/reference"

while IFS=$'\t' read -r id clone base headc day; do
    [[ -z $id ]] && continue
    label=$(echo "$id" | tr '/#' '--')
    clone="$work/clones/$clone"
    echo "== $id"
    empty
    /bin/zsh "$in/sample.sh" "$revid" "$clone" "$base" "$headc" "$out" "$label" \
        --tier 2 --resolution-cutoff "$day" --config "$config"
    printf '%s\trevid\t%s\n' "$label" "$(size)" >> "$out/caches.tsv"
    empty
    rm -rf "$ref"
    /bin/zsh "$in/reference.sh" "$clone" "$base" "$headc" "$ref" "$label"
    cp "$ref"/*.log "$out/reference/" 2>/dev/null
    cat "$ref/reference.tsv" >> "$out/reference/reference.tsv"
    rm -rf "$ref"
    printf '%s\treference\t%s\n' "$label" "$(size)" >> "$out/caches.tsv"
done < "$in/$list"
empty
restore
trap - EXIT
echo "guest caches after KiB $(size)" >> "$out/meta.txt"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
cat "$out/runs.tsv" "$out/reference/reference.tsv" "$out/caches.tsv"
