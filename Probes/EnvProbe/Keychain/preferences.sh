#!/bin/bash
k="$HOME/kc-x2"; rm -rf "$k"; mkdir -p "$k"
swiftc -O -o "$k/item" "/Volumes/My Shared Files/in/item.swift" 2>&1 | tail -2
base() { echo PATH="$PATH" USER="$USER" LOGNAME="$LOGNAME" HOME="$1" CFFIXED_USER_HOME="$1" TMPDIR="$1/tmp/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=C; }
check() { # home label
  local h=$1
  echo "== $2"
  find "$h/Library" -type f | sed "s|$h|<h>|" | tr '\n' ' '; echo
  echo -n "default: "; env -i $(base "$h") security default-keychain -d user 2>&1 | tr -s ' \n' ' '; echo
  echo -n "list: "; env -i $(base "$h") security list-keychains -d user 2>&1 | tr -s ' \n' ' '; echo
  echo -n "SecItemAdd: "; perl -e 'alarm 20; exec @ARGV' env -i $(base "$h") "$k/item" add "x2-$RANDOM" 2>&1 | tr '\n' ' '; echo " (exit ${PIPESTATUS[0]})"
}
mk() { local h=$1 name=$2; mkdir -p "$h/tmp" "$h/Library/Keychains"; local kc="$h/Library/Keychains/$name"
  env -i $(base "$h") security create-keychain -p "" "$kc" && env -i $(base "$h") security set-keychain-settings "$kc" && env -i $(base "$h") security unlock-keychain -p "" "$kc"; echo "$kc"; }
# (c) Preferences directory first, then -d user -s
h="$k/c"; mkdir -p "$h/Library/Preferences"; kc=$(mk "$h" revid-test.keychain-db)
env -i $(base "$h") security list-keychains -d user -s "$kc"; env -i $(base "$h") security default-keychain -d user -s "$kc"
sleep 1; check "$h" "(c) Library/Preferences made first, then list/default -s"
# (a) named login.keychain-db, no prefs
h="$k/a"; kc=$(mk "$h" login.keychain-db); check "$h" "(a) login.keychain-db, nothing else"
# (d) no Preferences dir, -d user -s (revid as committed)
h="$k/d"; kc=$(mk "$h" revid-test.keychain-db)
env -i $(base "$h") security list-keychains -d user -s "$kc"; env -i $(base "$h") security default-keychain -d user -s "$kc"
sleep 1; check "$h" "(d) as committed: no Preferences dir"
echo "== account: $(defaults read com.apple.security 2>&1 | grep -c kc-x)"
