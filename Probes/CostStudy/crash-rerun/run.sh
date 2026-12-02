#!/bin/zsh
# run.sh REVID REPO OUT LABEL LAST [FIRST]
#
# Runs `revid pr --base <base commit> --head <head commit> --format json` on a repository from
# make-repo.sh runs FIRST..LAST (FIRST defaults to 1), one after another. Per run i: OUT/LABEL.i.json (the report),
# OUT/LABEL.i.stderr, and one line in OUT/runs.tsv:
#   label <TAB> i <TAB> exit <TAB> wall seconds <TAB> load1 before <TAB> load1 after <TAB> uptime before <TAB> uptime after
zmodload zsh/datetime
set -u
revid=$1 repo=$2 out=$3 label=$4 last=$5 first=${6:-1}
mkdir -p "$out"
base=$(git -C "$repo" rev-parse HEAD~1)
head=$(git -C "$repo" rev-parse HEAD)
load1() { sysctl -n vm.loadavg | awk '{print $2}' }

for i in $(seq "$first" "$last"); do
  ub=$(uptime); lb=$(load1)
  t0=$EPOCHREALTIME
  (cd "$repo" && "$revid" pr --package-path "$repo" --base "$base" --head "$head" --format json) \
    > "$out/$label.$i.json" 2> "$out/$label.$i.stderr"
  ec=$?
  t1=$EPOCHREALTIME
  ua=$(uptime); la=$(load1)
  printf '%s\t%d\t%d\t%.1f\t%s\t%s\t%s\t%s\n' "$label" "$i" "$ec" $(( t1 - t0 )) "$lb" "$la" "$ub" "$ua" >> "$out/runs.tsv"
  print "$label.$i exit=$ec wall=$(( t1 - t0 ))"
done
