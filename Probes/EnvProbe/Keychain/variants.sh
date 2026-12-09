#!/bin/bash
# Keychain probe, guest only: splint #32's CredentialTests under environments that differ one at a time.
set -uo pipefail
out="/Volumes/My Shared Files/out"
clone="$HOME/revid/clones/1210677836"
head=7c7527763c41a72baa16a6931e001db799425344
work="$HOME/kc-probe"
cap=${CAP:-60}
rm -rf "$work"; mkdir -p "$work/pkg"
git -C "$clone" archive "$head" | tar -x -C "$work/pkg"
cd "$work/pkg"
swift build --build-tests --build-system swiftbuild > "$work/build.log" 2>&1 || { echo "build failed"; tail -20 "$work/build.log"; exit 1; }

now() { perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -e 'printf "%.3f\n", clock_gettime(CLOCK_MONOTONIC)'; }
tree() { local pid; echo "$1"; for pid in $(pgrep -P "$1"); do tree "$pid"; done; }
capped() { # log command...
    local log=$1; shift
    local marker="$log.capped"; rm -f "$marker"
    "$@" > "$log" 2>&1 &
    local pid=$!
    ( sleep "$cap"; victims=$(tree "$pid"); touch "$marker"; kill -TERM $victims; sleep 5; kill -KILL $victims $(tree "$pid") ) > /dev/null 2>&1 &
    local watchdog=$!
    wait "$pid"; local status=$?
    if [[ -e $marker ]]; then wait "$watchdog" 2>/dev/null; status=124; rm -f "$marker"
    else kill "$watchdog" 2>/dev/null; wait "$watchdog" 2>/dev/null; fi
    echo "$status"
}
fresh() { local d; d=$(mktemp -d "$work/home.XXXXXX"); mkdir -p "$d/tmp"; echo "$d"; }
stripped() { # home tmp [no-cffixed]: revid's testEnvironment (SwiftDeterminismControls) into e=(...)
    e=()
    for n in PATH DEVELOPER_DIR TOOLCHAINS SDKROOT USER LOGNAME; do [[ -n ${!n:-} ]] && e+=("$n=${!n}"); done
    e+=("HOME=$1")
    [[ ${3:-} == no-cffixed ]] || e+=("CFFIXED_USER_HOME=$1")
    e+=("TMPDIR=$2/" SWIFT_DETERMINISTIC_HASHING=1 TZ=UTC LC_ALL=C)
}
newsession() { perl -MPOSIX -e 'POSIX::setsid() or die "setsid: $!"; exec @ARGV or die "exec: $!"' -- "$@"; }
throwaway() { # home: an empty, unlocked keychain in the fresh home, made the user default there
    local kc="$1/Library/Keychains/revid-test.keychain-db"
    mkdir -p "$1/Library/Keychains" "$1/Library/Preferences"
    env HOME="$1" CFFIXED_USER_HOME="$1" security create-keychain -p "" "$kc" &&
    env HOME="$1" CFFIXED_USER_HOME="$1" security set-keychain-settings "$kc" &&
    env HOME="$1" CFFIXED_USER_HOME="$1" security unlock-keychain -p "" "$kc" &&
    env HOME="$1" CFFIXED_USER_HOME="$1" security list-keychains -d user -s "$kc" &&
    env HOME="$1" CFFIXED_USER_HOME="$1" security default-keychain -d user -s "$kc"
}
test_cmd=(swift test --skip-build --build-system swiftbuild --disable-xctest --filter CredentialTests)
results="$out/results.tsv"; : > "$results"
run() { # name command...
    local name=$1; shift
    local log="$work/$name.log" t0 t1 status summary
    t0=$(now); status=$(capped "$log" "$@"); t1=$(now)
    summary=$(grep -E 'Test run with|passed after|failed after|recorded an issue' "$log" | tail -2 | tr '\t\n' '  ' | cut -c1-300)
    printf '%s\t%s\t%.1f\t%s\n' "$name" "$status" "$(echo "$t1 - $t0" | bc)" "$summary" | tee -a "$results"
    cp "$log" "$out/$name.log"
}

security list-keychains -d user > "$out/account-keychains.txt" 2>&1; security default-keychain -d user >> "$out/account-keychains.txt" 2>&1

run 1-plain "${test_cmd[@]}"
h=$(fresh); run 2-home-only env HOME="$h" "${test_cmd[@]}"
h=$(fresh); run 3-cffixed-only env CFFIXED_USER_HOME="$h" "${test_cmd[@]}"
h=$(fresh); run 4-home-and-cffixed env HOME="$h" CFFIXED_USER_HOME="$h" "${test_cmd[@]}"
h=$(fresh); stripped "$HOME" "$h/tmp"; run 5-stripped-real-home env -i "${e[@]}" "${test_cmd[@]}"
run 6-new-session newsession "${test_cmd[@]}"
h=$(fresh); stripped "$h" "$h/tmp"; run 7-revid-env newsession env -i "${e[@]}" "${test_cmd[@]}"
h=$(fresh); stripped "$h" "$h/tmp" no-cffixed
run 8-revid-env-no-cffixed newsession env -i "${e[@]}" "${test_cmd[@]}"
h=$(fresh); throwaway "$h" > "$work/throwaway.log" 2>&1; echo "throwaway status $?" >> "$results"
env HOME="$h" CFFIXED_USER_HOME="$h" security default-keychain -d user >> "$results" 2>&1
stripped "$h" "$h/tmp"; run 9-revid-env-throwaway-keychain newsession env -i "${e[@]}" "${test_cmd[@]}"
env HOME="$h" CFFIXED_USER_HOME="$h" security dump-keychain "$h/Library/Keychains/revid-test.keychain-db" 2>&1 | grep -c 'co.searls.splint' | sed 's/^/throwaway items left: /' >> "$results"
security dump-keychain 2>/dev/null | grep -c 'co.searls.splint' | sed 's/^/login items left: /' >> "$results"
security list-keychains -d user > "$out/account-keychains-after.txt" 2>&1; security default-keychain -d user >> "$out/account-keychains-after.txt" 2>&1
echo done >> "$results"
