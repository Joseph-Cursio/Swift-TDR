#!/bin/zsh
# (d) A fresh Tier 2 run with E94's timing block, for PRs whose saved report predates it (schema < 1.3).
# Same command as the M0 real-repository run (run-v3.sh): JSON, profile defaults, no .revid.yml.
#
# usage: tier2.sh REVID REPOS_DIR OUT_DIR "package PR base head" ...
set -u
revid=$1 repos=$2 out=$3; shift 3
mkdir -p "$out"
zmodload zsh/datetime
for spec in "$@"; do
  parts=(${=spec})
  pkg=$parts[1] pr=$parts[2] base=$parts[3] head=$parts[4]
  f=$out/$pkg-$pr
  print -r -- "$(uptime)" > $f.uptime-before
  t0=$EPOCHREALTIME
  "$revid" pr --package-path "$repos/$pkg" --base "$base" --head "$head" --format json > $f.json 2> $f.stderr
  ec=$?
  t1=$EPOCHREALTIME
  print -r -- "$(uptime)" > $f.uptime-after
  printf 'exit=%d wall=%.1f base=%s head=%s\n' $ec $(( t1 - t0 )) $base $head > $f.meta
  print -r -- "$pkg-$pr exit=$ec wall=$(( t1 - t0 ))"
done
