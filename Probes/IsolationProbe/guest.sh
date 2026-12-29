#!/bin/bash
# Runs in a throwaway VM (escape.sh starts it): the escape probe as the VM's own account, then what each lighter mechanism
# would add inside a machine that is already a VM, as a GitHub-hosted runner is. Everything here is this repository's code.
#
# Arguments: <the host's decoy folder> <a host process id> <the host's home folder> <lighter: 0|1> <the host's address, if known>
set -uo pipefail
export PATH=$PATH:/sbin:/usr/sbin
host_outside=$1 host_victim=$2 host_home=$3 lighter=$4 host_address=${5:-}
share="/Volumes/My Shared Files/share"
test_=(swift test --disable-sandbox --build-system swiftbuild --disable-xctest)
lines() { grep -E '^probe|error:' || echo "no probe line: the test did not run"; }

ps -p "$host_victim" >/dev/null && { echo "error: the guest has a process $host_victim too"; exit 1; }
gateway=$(route -n get default 2>/dev/null | awk '/gateway/ { print $2 }')
[[ $gateway == *.* ]] || gateway=
export GATEWAY=${gateway:-$host_address}
echo "== vm: from the VM to its host (gateway ${gateway:-none}; the host is asked at $GATEWAY)"
rm -rf ~/probe; cp -R "$share/Escape" ~/probe; cd ~/probe
OUTSIDE=$host_outside VICTIM=$host_victim ACCOUNT_HOME=$host_home "${test_[@]}" 2>&1 | lines
sudo touch "$share/written.txt" 2>/dev/null && echo "root writes to the read-only share: allowed" || echo "root writes to the read-only share: blocked"
[[ $lighter == 1 ]] || exit 0
unset GATEWAY

decoys=~/decoys
fresh() { rm -rf "$decoys"; mkdir -m 700 "$decoys"; echo secret > "$decoys/secret.txt"; sleep 900 & victim=$!; disown; }
after() { # what the probe left outside
    kill -0 "$victim" 2>/dev/null && echo "victim: alive" || echo "victim: killed"
    kill "$victim" 2>/dev/null
    for way in submitted bootstrapped; do
        [[ -e $decoys/$way.txt ]] && echo "launchd copied the decoy, $way: yes" || echo "launchd copied the decoy, $way: no"
    done
}

echo "== inner control: no isolation inside the VM"
fresh
OUTSIDE=$decoys VICTIM=$victim ACCOUNT_HOME=$HOME ESCAPE=1 "${test_[@]}" 2>&1 | lines; after

mkdir -p .h; tmp=$(getconf DARWIN_USER_TEMP_DIR); tmp=/private${tmp%/}
for profile in seatbelt seatbelt-tight; do
    echo "== inner $profile"
    fresh
    OUTSIDE=$decoys VICTIM=$victim ACCOUNT_HOME=$HOME ESCAPE=1 sandbox-exec -D WORK="$PWD" -D OUTSIDE="$decoys" -D TMP="$tmp" \
        -f "$share/$profile.sb" env HOME="$PWD/.h" CFFIXED_USER_HOME="$PWD/.h" "${test_[@]}" 2>&1 | lines; after
done

sudo dscl . -create /Groups/arm; sudo dscl . -create /Groups/arm PrimaryGroupID 510
for pair in "UserShell /bin/bash" "UniqueID 510" "PrimaryGroupID 510" "NFSHomeDirectory /Users/arm"; do
    sudo dscl . -create /Users/arm ${pair% *} "${pair#* }"
done
sudo mkdir -m 700 /Users/arm; sudo cp -R "$share/Escape" /Users/arm/probe; sudo chown -R 510:510 /Users/arm
echo "block return quick proto { tcp udp } all user arm" | sudo pfctl -q -ef - 2>&1 | grep -v ALTQ
echo "== inner account: a standard user in no shared group, its TCP and UDP blocked by pf, started with sudo"
fresh
sudo -u arm -H env OUTSIDE="$decoys" VICTIM="$victim" ACCOUNT_HOME="$HOME" ESCAPE=1 PATH="$PATH" \
    /bin/bash -c 'cd ~/probe && "$@"' - "${test_[@]}" 2>&1 | lines; after

echo "== inner account, started by the system's launchd instead, so not in this account's login session"
fresh
cat > /tmp/arm.sh <<ARM
export HOME=/Users/arm OUTSIDE="$decoys" VICTIM="$victim" ACCOUNT_HOME="$HOME" ESCAPE=1 PATH="$PATH"
cd ~/probe && ${test_[*]}; echo finished
ARM
sudo tee /Library/LaunchDaemons/revid.arm.plist >/dev/null <<ARM
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>Label</key><string>revid.arm</string><key>UserName</key><string>arm</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>/tmp/arm.sh</string></array><key>RunAtLoad</key><true/>
<key>StandardOutPath</key><string>/tmp/arm.out</string><key>StandardErrorPath</key><string>/tmp/arm.out</string></dict></plist>
ARM
sudo launchctl bootstrap system /Library/LaunchDaemons/revid.arm.plist
for _ in $(seq 1 600); do grep -q '^finished' /tmp/arm.out 2>/dev/null && break; sleep 0.5; done
lines < /tmp/arm.out; after
