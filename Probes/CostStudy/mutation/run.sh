#!/bin/zsh
# Changed-line mutation cost on one real-repository PR (M0, issue #17: TK-13, SW-33, §7.11).
#
# usage: run.sh SWIFT_MUTATOR REPOS_DIR OUT_DIR "package PR base head" [CAP_SECONDS]
#
# The head is checked out in a fresh local clone under OUT_DIR (`git clone --no-hardlinks
# --no-checkout`, then a detached checkout), so the original clone is only read. SwiftMutator runs
# there with its defaults (no muter.conf.yml, so `swift test`; default operators, workers, timeouts
# and coverage) and SW-33's selection: `run --since <base> --changed-lines`. Its copy
# (`<package>_mutated.noindex`) and log folder (`<package>_muter_logs`) go beside the clone, inside
# OUT_DIR. The run is capped at CAP_SECONDS (default 2700, 45 min) by SIGINT, which SwiftMutator
# answers by writing its partial results; a capped run is a lower bound.
#
# Writes OUT_DIR/<package>-<PR>/: run.log (every output line prefixed with its epoch time),
# meta (exit, wall, load), uptime-before/-after, report.txt, report.json, and the log folder's
# results.jsonl and summary.json (copied up). With MUTER_CONFIG set to a muter.conf.yml outside the
# clone, the run reads it (`-c`) instead of working the configuration out; the variant is recorded
# in meta. The mutated copy and the clone are removed afterwards
# (their sizes are in meta) to keep the disk free.
set -u
sm=$1 repos=$2 out=$3 spec=$4 cap=${5:-2700}
parts=(${=spec})
pkg=$parts[1] pr=$parts[2] base=$parts[3] head=$parts[4]
zmodload zsh/datetime

W=$out/$pkg-$pr
rm -rf "$W"; mkdir -p "$W"
git clone --quiet --no-hardlinks --no-checkout "$repos/$pkg" "$W/$pkg" || exit 2
git -C "$W/$pkg" checkout --quiet --detach "$head" || exit 2
[[ -z $(git -C "$W/$pkg" status --porcelain) ]] || { print -u2 "dirty clone"; exit 2 }

load1() { sysctl -n vm.loadavg | awk '{print $2}' }
print -r -- "$(uptime)" > $W/uptime-before
l0=$(load1)
t0=$EPOCHREALTIME
# `timeout` sends SIGINT at the cap (SwiftMutator then writes partial results and exits 130), and
# SIGKILL 120 s later if it is still running. timeout itself exits 124 when the cap was reached.
cfg=()
[[ -n ${MUTER_CONFIG:-} ]] && { cfg=(-c "$MUTER_CONFIG"); cp "$MUTER_CONFIG" $W/muter.conf.yml }
( cd "$W/$pkg" && timeout -s INT -k 120 $cap "$sm" run "${cfg[@]}" --since "$base" --changed-lines \
    --skip-update-check -o "$W/report.txt" --report "json:$W/report.json" ) 2>&1 \
  | perl -MTime::HiRes=time -ne '$|=1; printf "%.3f %s", time, $_' > $W/run.log
ec=${pipestatus[1]}
t1=$EPOCHREALTIME
l1=$(load1)
print -r -- "$(uptime)" > $W/uptime-after

logdir=$(ls -d "$W/${pkg}_muter_logs"/*(N/) 2>/dev/null | tail -1)
[[ -n $logdir && -f $logdir/results.jsonl ]] && cp "$logdir/results.jsonl" $W/
[[ -n $logdir && -f $logdir/summary.json ]] && cp "$logdir/summary.json" $W/
copy_kb=$(du -sk "$W/${pkg}_mutated.noindex" 2>/dev/null | awk '{print $1}')
printf 'exit=%d wall=%.1f start=%.3f cap=%d load1_before=%s load1_after=%s copy_kb=%s config=%s base=%s head=%s\n' \
  $ec $(( t1 - t0 )) $t0 $cap $l0 $l1 "${copy_kb:-0}" "${MUTER_CONFIG:+muter.conf.yml}${MUTER_CONFIG:-default}" \
  $base $head > $W/meta
rm -rf "$W/${pkg}_mutated.noindex" "$W/$pkg"
print -r -- "$pkg-$pr exit=$ec wall=$(( t1 - t0 ))"
