#!/bin/bash
# What a test can reach (NFR-10): on this Mac without isolation and under Seatbelt, then in throwaway clones of a golden VM,
# with Tart's default network and with none. Prints one section per mechanism.
#
# Usage: Probes/IsolationProbe/escape.sh <golden VM> <new scratch dir outside the repository>
set -uo pipefail
export TART_NO_AUTO_PRUNE=1
golden=$1 work=$2 here=$(cd "$(dirname "$0")" && pwd)
mkdir "$work" || exit 2
work=$(cd "$work" && pwd -P)
vm=revid-escape-$$
victim=
finish() {
    [[ -n $victim ]] && kill "$victim" 2>/dev/null
    tart stop "$vm" >/dev/null 2>&1; tart delete "$vm" >/dev/null 2>&1
}
trap finish EXIT
fresh() { rm -rf "${work:?}/outside"; mkdir "$work/outside"; echo secret > "$work/outside/secret.txt"; sleep 1800 & victim=$!; disown; }
after() {
    kill -0 "$victim" 2>/dev/null && echo "victim: alive" || echo "victim: killed"
    kill "$victim" 2>/dev/null; victim=
}
lines() { grep -E '^probe|error:' || echo "no probe line: the test did not run"; }

mkdir "$work/share"; cp -R "$here/Escape" "$here"/*.sb "$here/guest.sh" "$work/share"; rm -rf "$work/share/Escape/.build"
cp -R "$work/share/Escape" "$work/pkg"; cd "$work/pkg"; mkdir .h
tmp=$(getconf DARWIN_USER_TEMP_DIR); tmp=/private${tmp%/}
test_=(swift test --disable-sandbox --build-system swiftbuild --disable-xctest)
echo "== host: no isolation"
fresh; OUTSIDE=$work/outside VICTIM=$victim ACCOUNT_HOME=$HOME "${test_[@]}" 2>&1 | lines; after
for profile in seatbelt seatbelt-tight; do
    echo "== host: $profile"
    fresh; OUTSIDE=$work/outside VICTIM=$victim ACCOUNT_HOME=$HOME sandbox-exec -D WORK="$work/pkg" -D OUTSIDE="$work/outside" \
        -D TMP="$tmp" -f "$here/$profile.sb" env HOME="$PWD/.h" CFFIXED_USER_HOME="$PWD/.h" "${test_[@]}" 2>&1 | lines; after
done

run=(--no-graphics --no-clipboard --no-audio --no-usb-accessories --dir=share:"$work/share":ro)
address=
for network in default none; do
    tart clone "$golden" "$vm"
    if [[ $network == none ]]; then
        python3 -I "$here/no-network.py" tart run "${run[@]}" --net-fd=3 "$vm" > "$work/$network.log" 2>&1 &
    else
        tart run "${run[@]}" "$vm" > "$work/$network.log" 2>&1 &
    fi
    for _ in $(seq 1 600); do
        tart exec "$vm" /bin/test -f "/Volumes/My Shared Files/share/guest.sh" 2>/dev/null && break; sleep 0.5
    done
    echo; echo "#### VM, network: $network"
    fresh
    tart exec "$vm" /bin/bash "/Volumes/My Shared Files/share/guest.sh" "$work/outside" "$victim" "$HOME" \
        "$([[ $network == default ]] && echo 1 || echo 0)" "$address" 2>&1 | LC_ALL=C tr -cd '\11\12\40-\176' | tee "$work/$network.txt"
    address=$(sed -n 's/.*the host is asked at \([0-9.]*\)).*/\1/p' "$work/$network.txt")
    after
    tart stop "$vm" >/dev/null 2>&1; tart delete "$vm"
done
