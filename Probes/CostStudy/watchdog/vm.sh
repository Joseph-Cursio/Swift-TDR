#!/bin/bash
# Runs guest.sh (or GUEST, e.g. guest2.sh) in the Tart VM revid-corpus (docs/corpus/vm-build.sh's VM), never on the host: it builds and
# tests apple/swift-homomorphic-encryption, third-party code. The guest already holds the corpus clones and a
# revid checkout from Probes/CostStudy/nfr15/vm-run.sh. The VM gets no credentials.
#
# Usage: Probes/CostStudy/watchdog/vm.sh <stage-dir>
#   <stage-dir>/in   read-only in the guest: the guest script and revid.bundle (this repository's HEAD as a git bundle)
#   <stage-dir>/out  the guest's results (see guest.sh)
# REV names the revid commit to build (default HEAD; the bundle must hold it); GUEST_ARGS are passed on.
set -uo pipefail
stage=$1
VM=${VM:-revid-corpus}
rev=${REV:-$(git -C "$(dirname "$0")" rev-parse HEAD)}
tart set "$VM" --cpu 6 --memory 10240
tart run --no-graphics --no-clipboard --dir=in:"$stage/in":ro --dir=out:"$stage/out" "$VM" > "$stage/tart.log" 2>&1 &
vm=$!
trap 'tart stop "$VM" >/dev/null 2>&1; wait $vm 2>/dev/null' EXIT
for _ in $(seq 1 120); do
    tart exec "$VM" /bin/test -f "/Volumes/My Shared Files/in/${GUEST:-guest.sh}" >/dev/null 2>&1 && break
    sleep 5
done
tart exec "$VM" /bin/bash "/Volumes/My Shared Files/in/${GUEST:-guest.sh}" "$rev" ${GUEST_ARGS:-} 2>&1 | LC_ALL=C tr -cd '\11\12\40-\176'
echo "exit ${PIPESTATUS[0]}"
