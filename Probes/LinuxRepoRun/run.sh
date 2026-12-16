#!/bin/bash
# Either guest: `revid pr` on every PR of prs.tsv, one at a time, or only on the named ones (<package>-<pr>).
# Arguments: the input directory, the work directory, the round's name, then PRs. Reports: <work>/out/<round>/.
in=$1; work=$2; round=$3; shift 3
cd "$work" || exit 1
mkdir -p "out/$round"
while IFS=$'\t' read -r repo pr base head; do
    name=${repo#*/}; id=$name-$pr
    if [ $# -gt 0 ]; then case " $* " in *" $id "*) ;; *) continue ;; esac; fi
    start=$(date +%s); status=0
    Swift-TDR/.build/release/revid pr --package-path "repos/$name" --base "$base" --head "$head" \
        --resolution-cutoff 2026-12-15 --format json \
        > "out/$round/$id.json" 2> "out/$round/$id.err" < /dev/null || status=$?
    echo "$id exit $status $(($(date +%s) - start))s"
done < "$in/prs.tsv" | tee -a "out/$round/log.txt"
