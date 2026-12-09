#!/bin/bash
set -uo pipefail
in="/Volumes/My Shared Files/in"; out="/Volumes/My Shared Files/out"; head=$1
work="$HOME/revid"; cd "$work/Swift-TDR"
git fetch -q "$in/revid.bundle" HEAD && git checkout -q -f --detach "$head" || exit 1
echo "== release build"; swift build -c release --product revid 2>&1 | tail -1
echo "== TestKeychainTests"; swift test --filter TestKeychainTests 2>&1 | grep -E 'Test run|passed|failed|error' | tail -8
echo "== SecItem checks"
k="$HOME/kc-round2"; rm -rf "$k"; mkdir -p "$k/home/tmp"
swiftc -O -o "$k/item" "$in/item.swift" 2>&1 | tail -3
h="$k/home"; kc="$h/Library/Keychains/revid-test.keychain-db"; mkdir -p "$h/Library/Keychains"
for c in "create-keychain -p '' $kc" "set-keychain-settings $kc" "unlock-keychain -p '' $kc" "list-keychains -d user -s $kc" "default-keychain -d user -s $kc"; do
  eval env HOME="$h" CFFIXED_USER_HOME="$h" security $c || echo "setup failed: $c"
done
e=(PATH="$PATH" USER="$USER" LOGNAME="$LOGNAME" HOME="$h" CFFIXED_USER_HOME="$h" TMPDIR="$h/tmp/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=C)
login="$HOME/Library/Keychains/login.keychain-db"
svc="revid-e109-probe-$$"
echo "redirected add:"; perl -e 'alarm 30; exec @ARGV' env -i "${e[@]}" "$k/item" add "$svc"
echo -n "in the test keychain: "; security find-generic-password -s "$svc" "$kc" >/dev/null 2>&1 && echo yes || echo no
echo -n "in the login keychain: "; security find-generic-password -s "$svc" "$login" >/dev/null 2>&1 && echo yes || echo no
svc2="revid-e109-login-$$"
echo "plain add to login:"; perl -e 'alarm 30; exec @ARGV' "$k/item" add "$svc2"
echo "redirected read of the login item:"; perl -e 'alarm 30; exec @ARGV' env -i "${e[@]}" "$k/item" read "$svc2"
echo "plain read of the login item:"; perl -e 'alarm 30; exec @ARGV' "$k/item" read "$svc2"
security delete-generic-password -s "$svc2" "$login" >/dev/null 2>&1 && echo "login item deleted"
echo "account default after: $(security default-keychain -d user)"
echo "== splint #32 under the study's protocol"
/bin/bash "$in/guest.sh" "$work/Swift-TDR" "$work/clones" "$out" < "$in/sample.tsv"
cp "$HOME/nfr15-work/revid-1.json" "$out/report.json" 2>/dev/null
cat "$out/timings.tsv"
