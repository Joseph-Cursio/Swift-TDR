#!/bin/zsh
# sample.sh REVID CLONE BASE HEAD OUT LABEL
#
# NFR-19: runs `revid pr --base BASE --head HEAD --format json` on CLONE (read only: revid exports
# trees with a private index file and never writes the checkout) and samples, about every 2 s
# while it runs, the disk use of its run directory: $TMPDIR/revid-arms/<uuid>/ (CleanCommand.scratchRoot,
# SwiftMatrixPipeline.run), found by its owner.pid (ScratchRuns.claim), which names this revid process.
#
# Writes OUT/LABEL.json (report), OUT/LABEL.stderr, OUT/LABEL.samples.tsv:
#   epoch seconds <TAB> run directory KiB (du -sk) <TAB> volume used KiB (df -k) <TAB> du -k -d 1 of the run directory, ';'-joined
# and one line in OUT/runs.tsv:
#   label <TAB> exit <TAB> wall s <TAB> samples <TAB> peak run KiB <TAB> peak df delta KiB <TAB> swiftpm cache KiB before <TAB> after <TAB> load1 before <TAB> load1 after <TAB> uptime before <TAB> uptime after
# Volume-used deltas include every other process writing to the volume (the machine is shared):
# they bound nothing, they are recorded beside the run directory's own figure.
zmodload zsh/datetime
set -u
revid=$1 clone=$2 base=$3 head=$4 out=$5 label=$6
mkdir -p "$out"
root=${TMPDIR:-/tmp}; root=${root%/}/revid-arms
cache=$HOME/Library/Caches/org.swift.swiftpm
load1() { sysctl -n vm.loadavg | awk '{print $2}' }
used() { df -k "$root/.." | awk 'NR==2 {print $3}' }

samples=$out/$label.samples.tsv; : > "$samples"
cache_before=$(du -sk "$cache" 2>/dev/null | awk '{print $1}')
ub=$(uptime); lb=$(load1)
df0=$(used)
t0=$EPOCHREALTIME
(cd "$clone" && exec "$revid" pr --package-path "$clone" --base "$base" --head "$head" --format json) \
  > "$out/$label.json" 2> "$out/$label.stderr" &
pid=$!

run=""
peak=0 peakdf=0 n=0
while kill -0 $pid 2>/dev/null; do
  if [[ -z $run ]]; then
    for f in $root/*/owner.pid(N); do
      [[ $(<$f) == $pid ]] && run=${f:h}
    done
  fi
  if [[ -n $run && -d $run ]]; then
    kb=$(du -sk "$run" 2>/dev/null | awk '{print $1}')
    parts=$(du -k -d 1 "$run" 2>/dev/null | awk -v r="$run/" '{sub(r, "", $2); printf "%s=%s;", $2, $1}')
    d=$(( $(used) - df0 ))
    printf '%.1f\t%s\t%s\t%s\n' $EPOCHREALTIME "${kb:-0}" "$d" "$parts" >> "$samples"
    (( ${kb:-0} > peak )) && peak=${kb:-0}
    (( d > peakdf )) && peakdf=$d
    (( n++ ))
  fi
  sleep 2
done
wait $pid; ec=$?
t1=$EPOCHREALTIME
ua=$(uptime); la=$(load1)
cache_after=$(du -sk "$cache" 2>/dev/null | awk '{print $1}')
left=$( [[ -n $run && -d $run ]] && echo "left:$run" || echo removed )
printf '%s\t%d\t%.1f\t%d\t%d\t%d\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$label" $ec $(( t1 - t0 )) $n $peak $peakdf \
  "$cache_before" "$cache_after" "$lb" "$la" "$ub" "$ua" "$left" >> "$out/runs.tsv"
print "$label exit=$ec wall=$(( t1 - t0 )) samples=$n peak_run_kib=$peak peak_df_delta_kib=$peakdf run_dir=$left"
