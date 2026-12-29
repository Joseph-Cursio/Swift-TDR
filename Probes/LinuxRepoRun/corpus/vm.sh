#!/bin/bash
# Host: runs guest.sh in a Tart VM, never on the host (it builds and runs third-party code).
#   linux  revid-linux (Ubuntu 24.04 arm64), inside the chroot of the swift:6.4.4-noble image's file system
#          (../linux-root.sh), as an unprivileged user
#   macos  revid-corpus (macOS 27.0), with DEVELOPER_DIR at a copy of Xcode 27.3 (Swift 6.4.4) in the guest
#
# Usage: Probes/LinuxRepoRun/corpus/vm.sh linux|macos <stage> <round> [label ...]
#   <stage>/in   read-only in the guest: revid.bundle, sample.tsv, guest.sh, linux-root.sh
#   <stage>/out  the round's reports are copied back to <stage>/out/<platform>/<round>/
# CLONES (default ~/xcode_projects/Swift-TDR-corpus-clones) is shared read-only; LIMIT goes to guest.sh.
set -uo pipefail
platform=$1 stage=$2 round=$3; shift 3
clones=${CLONES:-$HOME/xcode_projects/Swift-TDR-corpus-clones}
limit=${LIMIT:-2400}
case $platform in
    linux) VM=revid-linux ;;
    macos) VM=revid-corpus ;;
    *) echo "usage: $0 linux|macos <stage> <round> [label ...]" >&2; exit 2 ;;
esac
mkdir -p "$stage/out"
here=$(cd "$(dirname "$0")" && pwd)
{
    echo "invocation $(date -u +%Y-%m-%dT%H:%M:%SZ) $platform $round labels: ${*:-all}"
    for f in "$here/vm.sh" "$stage/in/guest.sh" "$stage/in/linux-root.sh" "$stage/in/sample.tsv" "$stage/in/revid.bundle"; do
        echo "$(basename "$f")_sha256 $(shasum -a 256 "$f" | cut -d' ' -f1)"
    done
    echo "tart $(tart --version)"
} >> "$stage/out/host-$platform-$round.txt"
tart set "$VM" --cpu 6 --memory 10240
tart run --no-graphics --no-clipboard --dir=in:"$stage/in":ro --dir=out:"$stage/out" --dir=clones:"$clones":ro "$VM" \
    > "$stage/tart-$platform.log" 2>&1 &
vm=$!
trap 'tart stop "$VM" >/dev/null 2>&1; wait $vm 2>/dev/null' EXIT
for _ in $(seq 1 120); do tart exec "$VM" true >/dev/null 2>&1 && break; sleep 5; done
clean() { LC_ALL=C tr -cd '\11\12\40-\176'; }
if [ "$platform" = linux ]; then
    tart exec "$VM" sudo bash -c 'mkdir -p /mnt/s && { mountpoint -q /mnt/s || mount -t virtiofs com.apple.virtio-fs.automount /mnt/s; } &&
        bash /mnt/s/in/linux-root.sh /mnt/s/in > /dev/null && mkdir -p /srv/swift/clones &&
        { mountpoint -q /srv/swift/clones || mount --bind /mnt/s/clones /srv/swift/clones; }' || exit 1
    tart exec "$VM" sudo chroot --userspec=1500:1500 /srv/swift env -i HOME=/home/tester USER=tester \
        PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 TMPDIR=/tmp LIMIT="$limit" \
        bash /in/guest.sh /in /home/tester/corpus /clones "$round" "$@" 2>&1 | clean
    status=${PIPESTATUS[0]}
    tart exec "$VM" sudo bash -c "mkdir -p /mnt/s/out/linux && rm -rf '/mnt/s/out/linux/${round:?}' &&
        cp -R '/srv/swift/home/tester/corpus/out/$round' /mnt/s/out/linux/"
else
    shared="/Volumes/My Shared Files"
    tart exec "$VM" env DEVELOPER_DIR=/Users/admin/lxreal/Xcode-27.3.app/Contents/Developer LIMIT="$limit" \
        /bin/bash "$shared/in/guest.sh" "$shared/in" /Users/admin/revid/lx "$shared/clones" "$round" "$@" 2>&1 | clean
    status=${PIPESTATUS[0]}
    tart exec "$VM" /bin/bash -c "mkdir -p '$shared/out/macos' && rm -rf '$shared/out/macos/${round:?}' &&
        cp -R '/Users/admin/revid/lx/out/$round' '$shared/out/macos/'"
fi
echo "exit $status"
