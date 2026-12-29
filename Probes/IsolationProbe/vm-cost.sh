#!/bin/bash
# The cost of one throwaway macOS VM per run (NFR-10): clone a stopped golden VM, boot it with no network, run job.sh twice (the
# first run meets a machine nothing has run on), stop it, delete it. Before each VM, job.sh runs twice on this Mac, for comparison;
# MAC=0 leaves that out. With PAIR=1 each round starts two VMs at once, the most the macOS licence allows, and skips this Mac's runs.
# PREPARE=1 first makes the golden VM from <golden VM>: job.sh once in a clone, then a clean shutdown; the rounds clone that.
#
# Usage: Probes/IsolationProbe/vm-cost.sh <golden VM> <rounds> <new scratch dir> <revid binary> > rounds.tsv
# Columns: round, machine, step, seconds, status, 1-minute load of this Mac after the step.
set -uo pipefail
export TART_NO_AUTO_PRUNE=1
golden=$1 rounds=$2 work=$3 revid=$4
here=$(cd "$(dirname "$0")" && pwd)
mkdir "$work" || exit 2
work=$(cd "$work" && pwd -P)
share=$work/share
mkdir "$share"; cp "$revid" "$share/revid"; cp "$here/job.sh" "$share"
cp -R "$here/../../docs/conformance/planted/m3-intended-change" "$share/fixture"
prefix=revid-cost-$$
finish() {
    for vm in $(tart list --source local --quiet | grep "^$prefix-"); do tart stop "$vm"; tart delete "$vm"; done >/dev/null 2>&1
}
trap finish EXIT
now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
timed() { # round machine step command...
    local round=$1 machine=$2 step=$3 start status=0; shift 3
    start=$(now)
    "$@" > "$work/$round-$machine-$step.log" 2>&1 || status=$?
    printf '%s\t%s\t%s\t%.2f\t%s\t%s\n' "$round" "$machine" "$step" "$(echo "$(now) - $start" | bc)" "$status" \
        "$(sysctl -n vm.loadavg | awk '{print $2}')"
}
ready() { for _ in $(seq 1 1200); do tart exec "$1" /bin/test -f "/Volumes/My Shared Files/share/job.sh" && return 0; sleep 0.25; done; return 1; }
gone() { while kill -0 "$1" 2>/dev/null; do sleep 0.1; done; }
halt() { tart stop "$1"; gone "$2"; }
one() { # round machine
    local round=$1 machine=$2 vm=$prefix-$1-$2 pid
    timed "$round" "$machine" clone tart clone "$golden" "$vm"
    python3 -I "$here/no-network.py" tart run --no-graphics --no-clipboard --no-audio --no-usb-accessories --net-fd=3 \
        --dir=share:"$share":ro "$vm" > "$work/$round-$machine-run.log" 2>&1 &
    pid=$!
    timed "$round" "$machine" boot ready "$vm"
    for job in job1 job2; do
        timed "$round" "$machine" $job tart exec "$vm" /bin/bash "/Volumes/My Shared Files/share/job.sh" "/Volumes/My Shared Files/share"
    done
    timed "$round" "$machine" stop halt "$vm" "$pid"
    printf '%s\t%s\tdisk-MiB\t%s\t0\t-\n' "$round" "$machine" "$(python3 -I "$here/private-size.py" "$HOME/.tart/vms/$vm")"
    timed "$round" "$machine" delete tart delete "$vm"
}
if [[ ${PREPARE:-0} == 1 ]]; then
    source=$golden golden=$prefix-prepared
    tart clone "$source" "$golden"
    python3 -I "$here/no-network.py" tart run --no-graphics --no-clipboard --no-audio --no-usb-accessories --net-fd=3 \
        --dir=share:"$share":ro "$golden" > "$work/prepared-run.log" 2>&1 &
    prepared=$!
    failed() { echo "error: preparing the golden VM failed ($1), see $work/prepared-*.log" >&2; exit 1; }
    ready "$golden" > /dev/null 2>&1 || failed "not ready"
    tart exec "$golden" /bin/bash "/Volumes/My Shared Files/share/job.sh" "/Volumes/My Shared Files/share" > "$work/prepared-job.log" 2>&1 \
        || failed job
    tart exec "$golden" /bin/bash -c 'sudo /sbin/shutdown -h now' > /dev/null 2>&1
    # Its status says nothing: the connection may go first.
    for _ in $(seq 1 600); do kill -0 "$prepared" 2>/dev/null || break; sleep 0.5; done
    ! kill -0 "$prepared" 2>/dev/null || failed "no shutdown"
fi
for round in $(seq 1 "$rounds"); do
    if [[ ${PAIR:-0} == 1 ]]; then
        one "$round" vm-a & a=$!
        one "$round" vm-b & b=$!
        wait $a $b
    else
        [[ ${MAC:-1} == 0 ]] || for job in job1 job2; do timed "$round" mac $job /bin/bash "$share/job.sh" "$share"; done
        one "$round" vm
    fi
done
