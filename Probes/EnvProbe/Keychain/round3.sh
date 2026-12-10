#!/bin/bash
# round3.sh <revid commit>: #20's Keychain checks under E109's actual setup, end to end. In the guest
# (vm.sh), revid is built at the commit and run as `revid pr --tier 0` on fixture/, a package of this
# repository's own whose one Swift Testing test probes the Keychain from inside the test process
# (fixture/Tests/ProbeTests/KeychainProbeTests.swift). It runs in the VM because it adds an item to the
# account's login keychain (and deletes it afterwards). <stage>/in holds this script, revid.bundle and
# fixture/; the probe's lines and revid's report land in <stage>/out.
set -uo pipefail
# revid's run directory is under FileManager's temporary directory: TMPDIR, else the user's temp dir.
export TMPDIR="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}"
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1
work="$HOME/revid"; cd "$work/Swift-TDR" || exit 1
git fetch -q "$in/revid.bundle" HEAD && git checkout -q -f --detach "$head" || exit 1
echo "== release build"
swift build -c release --product revid > "$out/revid-build.log" 2>&1 \
    || { echo "error: the release build failed" >&2; tail -20 "$out/revid-build.log"; exit 1; }
revid="$work/Swift-TDR/.build/release/revid"
login="$HOME/Library/Keychains/login.keychain-db"
service=revid-e109-login

echo "== the account before"
echo "default: $(security default-keychain -d user)"
echo "search list: $(security list-keychains -d user | tr -s ' \n' ' ')"
echo "login keychain: $(security show-keychain-info "$login" 2>&1)"

echo "== fixture repository"
f="$HOME/kc-round3"; rm -rf "$f"; mkdir -p "$f"; cp -R "$in/fixture/." "$f/"
cd "$f" || exit 1
git init -q && git add -A && git -c user.name=probe -c user.email=probe@example.invalid commit -qm base
base=$(git rev-parse HEAD)
sed -i '' 's/return 1/return 2/' Sources/Probe/Probe.swift
git -c user.name=probe -c user.email=probe@example.invalid commit -qam head
headc=$(git rev-parse HEAD)
echo "base $base head $headc"

echo "== login item (plain, -A)"
security delete-generic-password -s "$service" "$login" >/dev/null 2>&1
security add-generic-password -s "$service" -a a -w v -A "$login"; echo "added: $?"
echo "plain read: $(security find-generic-password -s "$service" -w "$login" 2>&1)"

echo "== revid pr --tier 0"
rm -rf /tmp/revid-e109-probe
"$revid" pr --package-path "$f" --base "$base" --head "$headc" --tier 0 --format json \
    > "$out/report.json" 2> "$out/revid.stderr"
echo "revid exit $?"
python3 -I - "$out/report.json" <<'PY'
import json, sys
report = json.load(open(sys.argv[1]))
for arm in report.get("header", {}).get("arms", []):
    print("arm", arm.get("arm"), arm.get("status"), (arm.get("status_detail") or "")[:160],
          "warnings:", arm.get("warnings"))
for row in report.get("rows", []):
    print("row", row.get("id"), row.get("class"), json.dumps(row.get("cells"))[:400])
print("timing total:", (report.get("timing") or {}).get("total_seconds"))
PY
for p in /tmp/revid-e109-probe/*.tsv; do
    echo "== probe $(basename "$p")"; cat "$p"; cp "$p" "$out/probe-$(basename "$p")"
done

echo "== the account after"
echo "login item: $(security find-generic-password -s "$service" -w "$login" 2>&1)"
for s in $(cut -f2 <(grep -h '^add-service' /tmp/revid-e109-probe/*.tsv)); do
    echo -n "probe item $s in the login keychain: "
    security find-generic-password -s "$s" "$login" >/dev/null 2>&1 && echo yes || echo no
done
security delete-generic-password -s "$service" "$login" >/dev/null 2>&1 && echo "login item deleted"
echo "default: $(security default-keychain -d user)"
echo "search list: $(security list-keychains -d user | tr -s ' \n' ' ')"
echo "run directories left: $(ls "${TMPDIR:-/tmp/}revid-arms" 2>/dev/null | wc -l | tr -d ' ')"
