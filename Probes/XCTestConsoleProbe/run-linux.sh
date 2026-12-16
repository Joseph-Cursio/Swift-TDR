#!/bin/sh
# SW-26: runs run.sh in the official Swift image (Docker), writing Captures/swift-<version>-linux/. The
# container has no network and sees this directory read-only, apart from Captures. Usage: ./run-linux.sh [image]
set -eu

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/Captures"
docker run --rm --network none -v "$here:/probe:ro" -v "$here/Captures:/probe/Captures" \
    "${1:-swift:6.4.4-noble}" sh /probe/run.sh
