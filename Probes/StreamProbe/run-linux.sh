#!/bin/sh
# SW-26, OQ-11: runs run.sh in the official Swift image, writing Captures/swift-<version>-linux/.
# Needs Docker and python3 on the host. The container has no network and sees this directory
# read-only, apart from Captures. Usage: ./run-linux.sh [image]
set -eu

here=$(cd "$(dirname "$0")" && pwd)
image=${1:-swift:6.4.4-noble}

docker run --rm --network none -v "$here:/probe:ro" -v "$here/Captures:/probe/Captures" "$image" sh /probe/run.sh
version=$(docker run --rm --network none "$image" swift --version 2>/dev/null \
    | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p' | head -n 1)
out="$here/Captures/swift-$version-linux"
docker image inspect "$image" --format 'image: {{index .RepoDigests 0}}' >> "$out/toolchain.txt"
python3 -I "$here/stack-frames.py" "$out" > "$out/stack-frames.txt"
