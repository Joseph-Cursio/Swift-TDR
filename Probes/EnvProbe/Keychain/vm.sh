#!/bin/bash
# Runs one guest script in the Tart VM revid-corpus (docs/corpus/vm-build.sh's VM), never on the host:
# this directory's scripts build and test searlsco/splint, third-party code, or change the guest's login
# keychain (round3.sh); Probes/CostStudy/disk/cold-cache.sh builds tuning-1 PRs.
#
# Usage: Probes/EnvProbe/Keychain/vm.sh <stage-dir> <script> [arguments...]
#   <stage-dir>/in   read-only in the guest: the script, item.swift, and for round2.sh a git bundle of
#                    this repository's HEAD (revid.bundle), Probes/CostStudy/nfr15/guest.sh and a one-line
#                    sample (sample.tsv, splint's line of sample-tuning-1.tsv); for round3.sh revid.bundle
#                    and fixture/; for cold-cache.sh revid.bundle, sample.sh, reference.sh and cold-cache.tsv
#                    (crash-rerun's crash-vm.sh: revid.bundle, make-repo.sh, streams.py, crash-vm.tsv;
#                    CostStudy/sweep's two guest.sh and CostStudy/coverage's guest.sh: as their READMEs list)
#   <stage-dir>/out  the guest's results
# The guest already holds the corpus clones and a revid checkout from Probes/CostStudy/nfr15/vm-run.sh.
set -uo pipefail
stage=$1 script=$2; shift 2
VM=${VM:-revid-corpus}
tart set "$VM" --cpu 6 --memory 10240
tart run --no-graphics --no-clipboard --dir=in:"$stage/in":ro --dir=out:"$stage/out" "$VM" > "$stage/tart.log" 2>&1 &
vm=$!
trap 'tart stop "$VM" >/dev/null 2>&1; wait $vm 2>/dev/null' EXIT
for _ in $(seq 1 120); do
    tart exec "$VM" /bin/test -f "/Volumes/My Shared Files/in/$script" >/dev/null 2>&1 && break
    sleep 5
done
tart exec "$VM" /bin/bash "/Volumes/My Shared Files/in/$script" "$@" 2>&1 | LC_ALL=C tr -cd '\11\12\40-\176'
echo "exit ${PIPESTATUS[0]}"
