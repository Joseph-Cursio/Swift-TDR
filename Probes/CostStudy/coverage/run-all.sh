#!/bin/zsh
# Driver for the coverage cost study (issue #16). One step at a time, never two builds at once.
#
# usage: [ONLY="package ..."] run-all.sh REPOS_DIR REPORTS_DIR OUT_DIR ROUND [pure|hybrid|held|all]
#   REPOS_DIR    clones named after the packages (read only: trees are exported with git archive)
#   REPORTS_DIR  revid PR reports (JSON) carrying the hybrid arms' overlay and selection
#   ROUND        1 runs plain first on odd-numbered PRs and cov first on even ones; 2 reverses it
# Timings: OUT_DIR/timings.tsv (lib.sh format); workspaces OUT_DIR/work; machine load OUT_DIR/load.txt.
set -u
here=${0:A:h}
repos=$1 reports=$2 out=$3 round=$4 what=${5:-all}
export TIMINGS=$out/timings.tsv
work=$out/work
mkdir -p "$work"
note() { print -r -- "$(date '+%F %T') $* | $(uptime | sed 's/.*load/load/')" >> "$out/load.txt" }

# package  PR  base  head  hybrid-report (relative to REPORTS_DIR, "-" for none)
prs=(
  "swift-log 522 109c380c2371099eea84742cf9e6b73f3436105e 4038b6a4f74a1426f47eb1dd5b4bb5628a15d597 results-v3/swift-log-522.json"
  "swift-http-types 155 46573d5db7d6fb38f986c406005ad1744f8d3fad bff4b6903cdc99dda49649dd52f46c11cfd3ed50 -"
  "swift-system 367 6a63f086f694071c4a25e608b90a30324d36a9ff 755a5b4b3de7b17ce8259f2a1e91225876e37562 -"
  "swift-numerics 352 20a774f1a679bed0b2e0133c00d1e109d3d2a5b4 a7d826ead09420d5e38221ff76c3e0ec9ea4ea8b results/swift-numerics-352-v2.json"
  "swift-custom-dump 170 924df7d28207eb4f3528e0ef403d24ef3657671c 90ca35c98c2141bd52ef4aa3ccc329237108f50d results/swift-custom-dump-170-v2.json"
  "swift-service-lifecycle 250 0c3343fa5492b8d4c622151046aac4d73b24fa42 7f9326b0326ff86e3646295ea6e891f68c471c5e -"
  "swift-argument-parser 961 93c68882a28d9c82cd87be0acb7d76e35494b9b5 f29e03f4f96125cd930a045b4c17145c7bd5557a results/swift-argument-parser-961-v2.json"
  "swift-async-algorithms 451 d9c26817af0127680e7c5efa1bdf11e83a2ec27b cbde9aed744bc058974e6bd5c0367ca55a6bf97c results-v3/swift-async-algorithms-451.json"
  "swift-case-paths 248 5ce3b8e89d6b05e5a369c356152303a10a7608a3 794f4b0a9cf32042592388d014f6a1ea987d323a results/swift-case-paths-248-v2.json"
)

i=0
for line in "${prs[@]}"; do
  (( i++ ))
  parts=(${=line})
  pkg=$parts[1] pr=$parts[2] base=$parts[3] head=$parts[4] rep=$parts[5]
  [[ -n ${ONLY:-} && " $ONLY " != *" $pkg "* ]] && continue   # ONLY="pkg ..." limits the run
  label="$pkg-$pr-r$round"
  if (( (i + round) % 2 == 0 )); then order=(plain cov); else order=(cov plain); fi
  if [[ $what == all || $what == pure ]]; then
    first=$order[1] second=$order[2]
    note "start pure $label $first"
    $here/arm.sh "$repos/$pkg" "$head" "$label" "$first" "$work"
    note "start pure $label $second"
    $here/arm.sh "$repos/$pkg" "$head" "$label" "$second" "$work" "$work/$label-$first/src/Package.resolved"
    note "end pure $label"
  fi
  if [[ $what == all || $what == held ]]; then
    note "start held $label"
    $here/held.sh "$work/$label-cov" "$repos/$pkg" "$base" "$head" "$label" 6
    note "end held $label"
  fi
  if [[ $what == all || $what == pure ]]; then
    rm -rf "$work/$label-plain/src/.build" "$work/$label-cov/src/.build"
  fi
  if [[ ( $what == all || $what == hybrid ) && $rep != - ]]; then
    for v in $order; do
      note "start hybrid $label R01 $v"
      $here/hybrid.sh "$repos/$pkg" "$reports/$rep" R01 "$base" "$head" "$label" "$v" "$work"
      rm -rf "$work/$label-R01-$v/src/.build"
    done
    note "end hybrid $label"
  fi
done
note "done round $round $what"
