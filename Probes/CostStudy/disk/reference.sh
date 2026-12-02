#!/bin/zsh
# reference.sh CLONE BASE HEAD OUT LABEL
#
# NFR-19's budget for one PR: two exported trees plus their build products. Each side is written
# the way revid writes a workspace (GitRepository.export: `git read-tree` into a private index file
# outside the clone, then `git checkout-index --all --prefix=`), resolved, and cold-built with
# revid's build command (`swift build --build-tests --build-system swiftbuild --no-color-diagnostics`,
# SwiftWorkspace.build). Appends to OUT/reference.tsv:
#   label <TAB> side <TAB> tree KiB <TAB> .build KiB <TAB> total KiB <TAB> build exit <TAB> build s <TAB> load1 before <TAB> load1 after
# and removes the side's directory afterwards.
zmodload zsh/datetime
set -u
clone=$1 base=$2 head=$3 out=$4 label=$5
mkdir -p "$out"
load1() { sysctl -n vm.loadavg | awk '{print $2}' }

for side in base head; do
  sha=${(P)side}
  dir=$out/$label-$side
  rm -rf "$dir" "$dir.index"; mkdir -p "$dir"
  GIT_INDEX_FILE=$dir.index git -C "$clone" read-tree --end-of-options "$sha"
  GIT_INDEX_FILE=$dir.index git -C "$clone" checkout-index --all --force --prefix="$dir/"
  rm -f "$dir.index"
  tree=$(du -sk "$dir" | awk '{print $1}')
  (cd "$dir" && swift package resolve) > "$out/$label-$side.resolve.log" 2>&1
  lb=$(load1); t0=$EPOCHREALTIME
  (cd "$dir" && swift build --build-tests --build-system swiftbuild --no-color-diagnostics) > "$out/$label-$side.build.log" 2>&1
  ec=$?
  t1=$EPOCHREALTIME; la=$(load1)
  build=$(du -sk "$dir/.build" 2>/dev/null | awk '{print $1}')
  total=$(du -sk "$dir" | awk '{print $1}')
  printf '%s\t%s\t%s\t%s\t%s\t%d\t%.1f\t%s\t%s\n' "$label" "$side" "$tree" "${build:-0}" "$total" $ec $(( t1 - t0 )) "$lb" "$la" >> "$out/reference.tsv"
  print "$label $side tree=$tree build=${build:-0} total=$total exit=$ec"
  rm -rf "$dir"
done
