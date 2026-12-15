#!/bin/bash
# What E109's keychain setup costs per test process, timed on its own, inside the Tart VM revid-corpus only (run
# with Probes/EnvProbe/Keychain/vm.sh): it also runs third-party tests. Usage: guest.sh <revid commit> <sample>
#
# <stage>/in holds this script, main.swift, revid.bundle, and a sample in select.py's format.
#   alone.tsv   variant, seconds. Through RevidCore's SupervisedProcess: the five `security` commands one by one
#               as revid ran them up to #29, all five in one `sh` as it runs them since, `/usr/bin/true`, and one
#               `ps` as ProcessSession starts it.
#               `one-shell` is the five commands in a shell with no supervisor, as ../guest.sh's walk runs them.
#   runs.tsv    from real `revid pr --tier 2` runs: PR, side, run, first keychain log's creation to the test
#               console's creation (the setup, inside E94's test span), and each log's share.
#   spans.tsv   the same runs' timing block: PR, arm, phase, channel, seconds, times.
set -uo pipefail
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}" GIT_TERMINAL_PROMPT=0
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"
head=$1 sample=$2 repetitions=20
root="${HOME:?}/revid"; work="${HOME:?}/va8-setup"; clones="$root/clones"; arms="${TMPDIR%/}/revid-arms"
revid="$root/Swift-TDR/.build/release/revid"; config="$root/Swift-TDR/docs/corpus/revid.yml"
now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }

rm -rf "${work:?}" "${arms:?}"; mkdir -p "$work/harness/Sources/setup" "$work/homes"
cd "$root/Swift-TDR" && git -c core.hooksPath=/dev/null fetch -q "$in/revid.bundle" HEAD \
    && git -c core.hooksPath=/dev/null -c advice.detachedHead=false checkout -q -f --detach "$head" || exit 1
swift build -c release --product revid > "$work/build.log" 2>&1 || { tail -20 "$work/build.log"; exit 1; }
cp "$in/main.swift" "$work/harness/Sources/setup/"
cat > "$work/harness/Package.swift" <<P
// swift-tools-version:6.2
import PackageDescription
let package = Package(name: "setup", platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Revid", path: "$root/Swift-TDR")],
    targets: [.executableTarget(name: "setup", dependencies: [.product(name: "RevidCore", package: "Revid")])])
P
(cd "$work/harness" && swift build -c release) > "$work/harness.log" 2>&1 || { tail -20 "$work/harness.log"; exit 1; }
echo "revid_commit $head
guest $(sw_vers -productVersion) $(sw_vers -buildVersion)
processes $(ps -A | wc -l)
started $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$out/meta.txt"
sleep 60

"$work/harness/.build/release/setup" "$work/homes" "$repetitions" > "$out/alone.tsv" || exit 1
for i in $(seq 1 "$repetitions"); do
    home="$work/homes/shell-$i"; k="$home/Library/Keychains/revid-test.keychain-db"
    mkdir -p "$home/tmp" "$home/Library/Keychains" "$home/Library/Preferences"
    t0=$(now)
    env -i PATH="$PATH" HOME="$home" CFFIXED_USER_HOME="$home" TMPDIR="$home/tmp/" TZ=UTC LC_ALL=C /bin/bash -c '
        security create-keychain -p "" "$1"; security set-keychain-settings "$1"; security unlock-keychain -p "" "$1"
        security list-keychains -d user -s "$1"; security default-keychain -d user -s "$1"' shell "$k" || exit 1
    printf 'one-shell\t%s\n' "$(echo "$(now) - $t0" | bc)" >> "$out/alone.tsv"
done

: > "$out/runs.tsv"; : > "$out/spans.tsv"
while IFS=$'\t' read -r id clone base tip cutoff _ <&3; do
    [[ -z $id ]] && continue
    sleep 30; echo "$id $(date -u +%H:%M:%S)"
    "$revid" pr --package-path "$clones/$clone" --base "$base" --head "$tip" --tier 2 --format json \
        --resolution-cutoff "$cutoff" --config "$config" --keep-workspaces > "$work/report.json" 2> "$work/revid.err" < /dev/null
    echo "  exit $?"
    /usr/bin/python3 -I - "$id" "$arms" "$work/report.json" "$out" <<'PY'
import glob, json, os, sys
pr, arms, report, out = sys.argv[1:]
with open(os.path.join(out, "runs.tsv"), "a") as handle:
    # One log per command up to #29's fix, one log for the whole setup since.
    for first in sorted(glob.glob(arms + "/**/keychain-1.txt", recursive=True)
                        + glob.glob(arms + "/**/keychain.txt", recursive=True)):
        folder = os.path.dirname(first)
        logs = ["keychain.txt"] if first.endswith("keychain.txt") else [f"keychain-{n}.txt" for n in range(1, 6)]
        born = [os.stat(os.path.join(folder, name)).st_birthtime for name in logs + ["console.txt"]]
        steps = [b - a for a, b in zip(born, born[1:])]
        where = os.path.relpath(folder, arms).split(os.sep)
        print(pr, "/".join(where[1:]), f"{born[-1] - born[0]:.3f}", *(f"{s:.3f}" for s in steps), sep="\t", file=handle)
with open(os.path.join(out, "spans.tsv"), "a") as handle:
    for arm in json.load(open(report))["timing"]["arms"]:
        for phase in ("tests", "selection_tests"):
            for t in arm[phase]:
                print(pr, arm["arm"], phase, t["channel"], t["seconds"], t["times"], sep="\t", file=handle)
PY
    rm -rf "${arms:?}"
done 3< "$in/$sample"
rm -rf "${work:?}"
echo "finished $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$out/meta.txt"
