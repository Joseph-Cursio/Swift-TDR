#!/bin/bash
# Starts guest.sh or corpus-guest.sh in the Tart macOS VM, from a stage directory prepared as below:
#   Probes/EnvProbe/Keychain/vm.sh <stage> macos.sh <script> <label ...>
# <stage>/in holds this file, <script>, sample.tsv, revid.bundle and, for corpus-guest.sh, mutator.bundle and swift-test.yml.
set -uo pipefail
in="/Volumes/My Shared Files/in"
script=$1; shift
export IN="${TMPDIR:?}/in" OUT="/Volumes/My Shared Files/out" TIER="${TIER:-2}"
rm -rf "${TMPDIR:?}/in"; cp -R "$in" "$IN"
exec /bin/bash "$IN/$script" "$@"
