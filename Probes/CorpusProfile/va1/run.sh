#!/bin/bash
# VA-1's runs in a Linux container. Building a drawn PR runs third-party code, so nothing of the host is mounted: the
# inputs are copied in, the reports copied out, and the guest is an unprivileged user in Docker's own VM.
#
# Usage: Probes/CorpusProfile/va1/run.sh <new results dir outside the repository> <label ...>
# Environment: IMAGE (default swift:6.4-noble), CPUS (default 0-5), LIMIT (seconds per PR, default 3600),
# MODE=classify (static classification only, no build of the PR).
set -euo pipefail
results=$1; shift
[[ -e $results ]] && { echo "error: $results exists" >&2; exit 2; }
repo=$(git rev-parse --show-toplevel)
here="$repo/Probes/CorpusProfile/va1"
name=revid-va1-$$
stage=$(mktemp -d "${TMPDIR:-/tmp}/revid-va1.XXXXXX")
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$stage"' EXIT
mkdir "$stage/in"
git -C "$repo" bundle create "$stage/in/revid.bundle" HEAD 2>/dev/null
cp "$here/sample-tuning-1.tsv" "$stage/in/sample.tsv"
cp "$here/guest.sh" "$stage/in/guest.sh"
docker run -d --init --name "$name" --cpuset-cpus "${CPUS:-0-5}" --pids-limit 4096 --security-opt no-new-privileges \
    "${IMAGE:-swift:6.4-noble}" sleep infinity >/dev/null
docker cp -q "$stage/in" "$name:/in"
# libsqlite3-dev: PureSQL links the system SQLite, and its own Linux CI installs it.
docker exec "$name" bash -c 'apt-get -qq update && apt-get -qq install -y libsqlite3-dev >/dev/null 2>&1; useradd -m -u 1500 tester; chmod -R a+rX /in'
docker exec --user tester -e HOME=/home/tester -e USER=tester -e LIMIT="${LIMIT:-3600}" -e MODE="${MODE:-pr}" "$name" bash /in/guest.sh "$@" 2>&1 \
    | LC_ALL=C tr -cd '\11\12\40-\176' || true
mkdir -p "$results"
docker cp -q "$name:/home/tester/out/." "$results"
