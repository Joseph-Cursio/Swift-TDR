#!/bin/bash
# Linux guest, as root: unpacks the swift:6.4.4-noble image's file system and prepares it for a chroot.
# Argument: the read-only input directory, holding swift-root.tar.gz (`docker export` of the image).
set -eu
in=$1; root=/srv/swift
if [ ! -e "$root/.ready" ]; then
    mkdir -p "$root"
    tar -xzf "$in/swift-root.tar.gz" -C "$root" --numeric-owner
    touch "$root/.ready"
fi
for m in proc sys dev dev/pts; do mountpoint -q "$root/$m" || mount --bind "/$m" "$root/$m"; done
mkdir -p "$root/in"; mountpoint -q "$root/in" || mount --bind "$in" "$root/in"
cp -L /etc/resolv.conf "$root/etc/resolv.conf"; echo "127.0.0.1 localhost" > "$root/etc/hosts"
grep -q '^tester:' "$root/etc/passwd" || chroot "$root" useradd -m -s /bin/bash -u 1500 tester
chmod 1777 "$root/tmp"
# Every later command: chroot --userspec=1500:1500 /srv/swift env -i HOME=/home/tester USER=tester \
#   PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 TMPDIR=/tmp bash -c 'cd; …'
chroot "$root" swift --version
