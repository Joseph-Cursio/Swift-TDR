#!/bin/zsh
# run-all.sh REVID REPOS OUT
#
# NFR-19 over five PRs of the M0 real-repository run (base/head SHAs as in its run-v2.sh): for each,
# one sampled `revid pr` (sample.sh), then the two-tree reference (reference.sh), one step at a time.
# ONLY="swift-log-522 ..." limits it.
set -u
revid=$1 repos=$2 out=$3
here=${0:A:h}
prs=(
  swift-log:522:109c380c2371099eea84742cf9e6b73f3436105e:4038b6a4f74a1426f47eb1dd5b4bb5628a15d597
  swift-numerics:352:20a774f1a679bed0b2e0133c00d1e109d3d2a5b4:a7d826ead09420d5e38221ff76c3e0ec9ea4ea8b
  swift-async-algorithms:451:d9c26817af0127680e7c5efa1bdf11e83a2ec27b:cbde9aed744bc058974e6bd5c0367ca55a6bf97c
  swift-argument-parser:961:93c68882a28d9c82cd87be0acb7d76e35494b9b5:f29e03f4f96125cd930a045b4c17145c7bd5557a
  swift-case-paths:248:5ce3b8e89d6b05e5a369c356152303a10a7608a3:794f4b0a9cf32042592388d014f6a1ea987d323a
)
for spec in $prs; do
  parts=(${(s/:/)spec}); repo=$parts[1] pr=$parts[2] base=$parts[3] head=$parts[4]
  label=$repo-$pr
  [[ -n ${ONLY-} && " $ONLY " != *" $label "* ]] && continue
  "$here/sample.sh" "$revid" "$repos/$repo" "$base" "$head" "$out" "$label"
  "$here/reference.sh" "$repos/$repo" "$base" "$head" "$out/reference" "$label"
done
