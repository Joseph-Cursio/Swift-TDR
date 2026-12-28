#!/bin/bash
# guest.sh in a Linux container. Building a drawn PR runs third-party code, so nothing of the host is mounted: the inputs
# are copied in, the results copied out, and the guest is an unprivileged user in Docker's own VM.
#
# Usage: Probes/CorpusProfile/va7/run.sh <new results dir outside the repository> <label ...>
# Environment: IMAGE (default swift:6.4-noble; an image committed after a first run saves building revid again), CPUS (default 0-7), TIER (default 0).
set -euo pipefail
results=$1; shift
[[ -e $results ]] && { echo "error: $results exists" >&2; exit 2; }
repo=$(git rev-parse --show-toplevel)
here="$repo/Probes/CorpusProfile/va7"
name=revid-va7-$$
stage=$(mktemp -d "${TMPDIR:-/tmp}/revid-va7.XXXXXX")
# Whatever ends the run, the finished PRs are copied out before the container goes.
finish() {
    rm -rf "${stage:?}"
    mkdir -p "$results"
    if docker cp -q "$name:/home/tester/out/." "$results"; then
        docker rm -f "$name" >/dev/null
    else
        echo "error: nothing copied out; the container $name is kept" >&2
    fi
}
trap finish EXIT
mkdir "$stage/in"
git -C "$repo" bundle create "$stage/in/revid.bundle" HEAD 2>/dev/null
cp "$here/sample-tuning-1.tsv" "$stage/in/sample.tsv"
cp "$here/guest.sh" "$stage/in/guest.sh"
docker run -d --init --name "$name" --cpuset-cpus "${CPUS:-0-7}" --pids-limit 4096 --security-opt no-new-privileges \
    "${IMAGE:-swift:6.4-noble}" sleep infinity >/dev/null
docker exec "$name" mkdir -p /in
docker cp -q "$stage/in/." "$name:/in"
# libsqlite3-dev: PureSQL links the system SQLite, and its own Linux CI installs it.
docker exec "$name" bash -c 'apt-get -qq update && apt-get -qq install -y libsqlite3-dev python3 >/dev/null 2>&1
rm -rf /home/tester/out; id tester >/dev/null 2>&1 || useradd -m -u 1500 tester; chmod -R a+rX /in'
docker exec --user tester -e HOME=/home/tester -e USER=tester -e LANG=C.UTF-8 -e IN=/in -e OUT=/home/tester/out \
    -e TIER="${TIER:-0}" "$name" bash /in/guest.sh "$@" 2>&1 | LC_ALL=C tr -cd '\11\12\40-\176' || true
