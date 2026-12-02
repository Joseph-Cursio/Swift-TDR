#!/bin/zsh
# Driver: run.sh on each PR, one at a time. Before each run it waits (up to WAIT seconds, default
# 300) for the 1-minute load average to fall below MAXLOAD (default 4), and records how long it waited.
#
# usage: run-all.sh SWIFT_MUTATOR REPOS_DIR OUT_DIR "package PR base head" ...
set -u
sm=$1 repos=$2 out=$3; shift 3
here=${0:A:h}
mkdir -p "$out"
zmodload zsh/datetime
: ${MAXLOAD:=4} ${WAIT:=300} ${CAP:=2700}
for spec in "$@"; do
  parts=(${=spec})
  w0=$EPOCHREALTIME
  while (( $(sysctl -n vm.loadavg | awk '{print $2}') >= MAXLOAD && EPOCHREALTIME - w0 < WAIT )); do sleep 10; done
  printf '%s-%s waited=%.0f load1=%s\n' $parts[1] $parts[2] $(( EPOCHREALTIME - w0 )) \
    "$(sysctl -n vm.loadavg | awk '{print $2}')" >> "$out/waits.txt"
  "$here/run.sh" "$sm" "$repos" "$out" "$spec" $CAP
done
