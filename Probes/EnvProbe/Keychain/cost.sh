#!/bin/bash
k="$HOME/kc-x3"; rm -rf "$k"; mkdir -p "$k"
base() { echo PATH="$PATH" USER="$USER" LOGNAME="$LOGNAME" HOME="$1" CFFIXED_USER_HOME="$1" TMPDIR="$1/tmp/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=C; }
now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
t0=$(now)
for i in $(seq 1 20); do
  h="$k/$i"; kc="$h/Library/Keychains/revid-test.keychain-db"; mkdir -p "$h/tmp" "$h/Library/Keychains" "$h/Library/Preferences"
  for c in "create-keychain -p '' $kc" "set-keychain-settings $kc" "unlock-keychain -p '' $kc" "list-keychains -d user -s $kc" "default-keychain -d user -s $kc"; do eval env -i $(base "$h") security $c; done
done
t1=$(now); echo "20 setups: $(echo "$t1 - $t0" | bc) s"
echo "list as printed:"; env -i $(base "$k/1") security list-keychains -d user | od -c | head -5
