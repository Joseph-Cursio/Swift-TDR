#!/bin/bash
# Runs `td-review pr` in a throwaway macOS virtual machine with no network (NFR-10), for code that you don't trust. The code
# is never run on this Mac, and reaches none of its files, programs or clipboard. Needs Tart (https://tart.run).
#
# Once:      Scripts/review-in-vm.sh --prepare
#            Makes the machine that every run copies, from an image with macOS and Xcode: 70 GB to download, 100 GB on disk.
# Each time, in your clone of the package, with the pull request fetched but not checked out or built:
#            <this folder>/review-in-vm.sh <head> [options of td-review pr]
#            review-in-vm.sh pr-12
#            review-in-vm.sh pr-12 --base "$(git merge-base origin/release-1 pr-12)" --format markdown
#            For a package in a subfolder, run it in that folder.
#
# The report goes to standard output and everything else to standard error. The exit code is that of `td-review pr`: 0, 2 or 3.
# It is also 2 if the script can't start. Any other means that there is no complete report: 130 or 143 if it was stopped, else 1.
# A package with dependencies can't fetch them in there, so there is no report for one. Submodules stay empty.
# Environment: GOLDEN (td-review-golden), TD_REVIEW (the td-review on your PATH), LIMIT_MINUTES (60) for one run; with
# --prepare also IMAGE, CPUS (4) and MEMORY_MB (8192).
set -euo pipefail
export TART_NO_AUTO_PRUNE=1   # `tart clone` may otherwise delete images to make room.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY   # Set by git when an alias runs this.

GOLDEN=${GOLDEN:-td-review-golden}
IMAGE=${IMAGE:-ghcr.io/cirruslabs/macos-golden-gate-xcode:27.3}
CPUS=${CPUS:-4}
MEMORY_MB=${MEMORY_MB:-8192}
LIMIT_MINUTES=${LIMIT_MINUTES:-60}
here=$(cd "$(dirname "$0")" && pwd)
shared="/Volumes/My Shared Files/share"

fail() { echo "error: $*" >&2; exit 2; }
note() { echo "$*" >&2; }
exists() { tart list --source local --quiet | grep -Fxq -- "$1"; }

work= vm= machine= watch=
finish() {
    if [[ -n $watch ]]; then kill "$watch" 2>/dev/null || true; fi
    if [[ -n $machine ]]; then
        tart stop "$vm" || true
        wait "$machine" || true
    fi >/dev/null 2>&1
    if [[ -n $vm ]]; then tart delete "$vm" >/dev/null 2>&1 || true; fi
    if [[ -n $work ]]; then rm -rf "$work"; fi
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# Starts $vm with a network card that is connected to nothing and without this Mac's clipboard, and waits until it answers.
start() {
    python3 -I "$here/no-network.py" tart run --no-graphics --no-clipboard --no-audio --no-usb-accessories --net-fd=3 \
        --dir=share:"$work/share":ro "$vm" > "$work/machine.log" 2>&1 &
    machine=$!
    for _ in $(seq 1 600); do
        if tart exec "$vm" /bin/test -f "$shared/guest.sh" >/dev/null 2>&1; then return; fi
        kill -0 "$machine" 2>/dev/null || { cat "$work/machine.log" >&2; fail "the virtual machine stopped"; }
        sleep 0.5
    done
    fail "the virtual machine didn't answer within 5 minutes"
}

# What the machine prints, without the control characters that could make a terminal do something. It is read in blocks, as
# code in there can print a line that never ends, and bytes that aren't text.
printable() {
    perl -MEncode -e '
        binmode STDOUT, ":utf8";
        $| = 1;   # The lines that say what it is doing come one by one.
        my ($rest, $total) = ("", 0);
        while (sysread STDIN, $rest, 65536, length $rest) {
            my $text = decode("UTF-8", $rest, Encode::FB_DEFAULT | Encode::STOP_AT_PARTIAL);
            $total += length $text;
            die "error: the machine printed more than 200 million characters\n" if $total > 200_000_000;
            $text =~ s/(?![\t\n])[\p{Cc}\p{Cf}]//g;
            print $text or die "error: the report could not be written: $!\n";
        }
        print "\x{FFFD}" if length $rest;
        close STDOUT or die "error: the report could not be written: $!\n"'
}

# After a `kill -9` or a crash of this script, its machine goes on, with the code in it. Both names have the script's number.
remove_leftovers() {
    local name number
    for name in $(tart list --source local --quiet | grep -E '^td-review-run-[0-9]+$'); do
        if kill -0 "${name##*-}" 2>/dev/null; then continue; fi
        note "removing $name, which an interrupted run left behind"
        tart stop "$name" >/dev/null 2>&1 || true
        tart delete "$name" >&2 || true
    done
    for name in "${TMPDIR:-/tmp}"/td-review-vm.*.??????; do
        number=${name%.*}
        number=${number##*.}
        if [[ ! $number =~ ^[0-9]+$ || ! -d $name || -L $name || ! -O $name ]] || kill -0 "$number" 2>/dev/null; then continue; fi
        note "removing $name, which an interrupted run left behind"
        rm -rf "$name"
    done
}

command -v tart >/dev/null || fail "Tart isn't installed (brew install --cask tart)"
[[ $# -ge 1 && $1 != -h && $1 != --help ]] || { sed -n '2,/^set /p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//' >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/td-review-vm.$$.XXXXXX")
mkdir "$work/share"
remove_leftovers

if [[ $1 == --prepare ]]; then
    [[ $# == 1 ]] || fail "--prepare takes no other argument"
    ! exists "$GOLDEN" || fail "there is a machine $GOLDEN already (tart delete $GOLDEN removes it)"
    note "fetching $IMAGE, unless it is here already"
    vm=$GOLDEN-new
    ! exists "$vm" || tart delete "$vm"
    tart clone "$IMAGE" "$vm" >&2
    tart set "$vm" --cpu "$CPUS" --memory "$MEMORY_MB"
    # The first start and the first build are slow, and write much that every copy would write again.
    cat > "$work/share/guest.sh" <<'GUEST'
set -euo pipefail
mkdir /tmp/first; cd /tmp/first
swift package init --type library --name First --enable-swift-testing --enable-xctest >/dev/null
swift test >/dev/null 2>&1
cd /; rm -rf /tmp/first
swift --version 2>&1 | sed -n 1p   # Not `head`: it ends early, and then this can fail.
GUEST
    note "starting it once, and building a small package in it"
    start
    tart exec "$vm" /bin/bash "$shared/guest.sh" | printable >&2 || fail "the machine couldn't build a small package"
    tart exec "$vm" /usr/bin/sudo /sbin/shutdown -h now >/dev/null 2>&1 || true   # The connection may go first.
    wait "$machine" || true
    machine=
    tart rename "$vm" "$GOLDEN"
    vm=
    note "$GOLDEN is ready"
    exit 0
fi

head=$1; shift
[[ $head != -* ]] || fail "name the pull request's branch or commit first: review-in-vm.sh <head> [options]"
base= given= options=()
while [[ $# -gt 0 ]]; do
    case $1 in
        --base) [[ $# -ge 2 ]] || fail "--base needs a revision"; base=$2 given=1; shift 2 ;;
        --base=*) base=${1#*=} given=1; shift ;;
        --head | --head=* | --package-path | --package-path=* | --config | --config=* | --pass-env | --pass-env=* | --keep-workspaces)
            fail "${1%%=*} can't be used here" ;;
        *) options+=("$1"); shift ;;
    esac
done
[[ -z $given || -n $base ]] || fail "--base needs a revision; the value is empty"
exists "$GOLDEN" || fail "there is no machine $GOLDEN yet: run $0 --prepare"
tool=${TD_REVIEW:-$(command -v td-review || true)}
[[ -x $tool ]] || fail "td-review isn't on your PATH, and TD_REVIEW doesn't name it"
[[ $LIMIT_MINUTES =~ ^[1-9][0-9]{0,4}$ ]] || fail "LIMIT_MINUTES must be a number of minutes"
top=$(git rev-parse --show-toplevel) || fail "run this in your clone of the package"
folder=$(git rev-parse --show-prefix)
commit=$(git rev-parse --verify --quiet "$head^{commit}") || fail "'$head' does not name a commit"
start=
if [[ -n $base ]]; then
    start=$(git rev-parse --verify --quiet "$base^{commit}") || fail "'$base' does not name a commit"
fi

# Only git's objects go in, and only what these commits and the project's main branches reach. The branches keep their names, so
# that TD-Review chooses the base in there as it would here, with the same warnings (E134). Nothing of the pull request is run,
# checked out or read here, other than by git.
default=$(git symbolic-ref --quiet refs/remotes/origin/HEAD) || default=
main_branches() {
    local name
    printf 'refs/%s\n' {remotes/origin,remotes/upstream,heads}/{main,master} remotes/upstream/HEAD
    if [[ -n $default ]]; then printf '%s\n' "$default" "refs/remotes/upstream/${default#refs/remotes/origin/}"; fi
    for name in "$head" ${base:+"$base"}; do
        git rev-parse --symbolic-full-name "$name" 2>/dev/null | grep '^refs/' || true
    done
}
branches=()
while read -r branch; do
    if git rev-parse --verify --quiet "$branch^{commit}" >/dev/null; then branches+=("+$branch:$branch"); fi
done < <(main_branches | sort -u)
inside=$work/share/repository.git
git init --quiet --bare --template= --object-format="$(git rev-parse --show-object-format)" "$inside" \
    || fail "git couldn't make a copy of the repository"
# In a partial clone, git may have to fetch some of the objects first; of a shallow one, it takes what there is.
GIT_NO_LAZY_FETCH=0 git -C "$inside" -c core.hooksPath=/dev/null -c protocol.version=2 fetch --quiet --no-tags --update-shallow "$top" \
    "$commit:refs/td-review/head" ${start:+"$start:refs/td-review/base"} ${branches[@]+"${branches[@]}"} \
    || fail "git couldn't copy the commits"
for name in head ${start:+base}; do
    git -C "$inside" rev-parse --verify --quiet "refs/td-review/$name^{tree}" >/dev/null \
        || fail "git didn't copy the $name commit"
done
if [[ -n $default ]]; then git -C "$inside" symbolic-ref refs/remotes/origin/HEAD "$default"; fi
cp "$tool" "$work/share/td-review"
cat > "$work/share/guest.sh" <<'GUEST'
set -euo pipefail
shared=$1 folder=$2 head=$3 base=$4; shift 4
mkdir ~/review
cp -R "$shared/repository.git" ~/review/.git
cd ~/review
git config core.bare false
git checkout --quiet --detach refs/td-review/head
mkdir -p "./$folder"

# The name that was given, for the report, if it names the same commit in here.
name() {
    local commit
    commit=$(git rev-parse --verify "refs/td-review/$2^{commit}")
    if [[ $(git rev-parse --verify --quiet "$1^{commit}") == "$commit" ]]; then echo "$1"; else echo "$commit"; fi
}
compared=(--head "$(name "$head" head)" ${base:+--base "$(name "$base" base)"})

# Without its dependencies a package doesn't build, and the report would say that of the package itself. A manifest that can't
# be read, or one that names a folder that isn't there, is another matter, and the report says so.
can_resolve() {
    git worktree add --quiet --detach ~/resolve "$1"
    if [[ -d ~/resolve/$folder ]] && cd ~/resolve/"$folder" && swift package dump-package >/dev/null 2>&1 \
        && ! swift package resolve >~/resolve.log 2>&1 </dev/null && ! grep -q 'cannot be accessed' ~/resolve.log; then
        echo "error: SwiftPM can't get the package's dependencies at ${1:0:12}, as there is no network in here:" >&2
        tail -5 ~/resolve.log >&2
        exit 2
    fi
    cd ~/review
    git worktree remove --force ~/resolve
}
submodules=$(git ls-tree -r HEAD | sed -n 's/^160000 [^	]*	//p' | paste -s -d ' ' -)
if [[ -n $submodules ]]; then echo "warning: submodules stay empty in here: $submodules" >&2; fi
can_resolve "$(git rev-parse HEAD)"
cd "./$folder"
chosen=$("$shared/td-review" classify "${compared[@]}" --format json 2>/dev/null \
    | plutil -extract header.base raw - 2>/dev/null) || chosen=
cd ~/review
if [[ -n $chosen ]]; then can_resolve "$chosen"; fi
cd "./$folder"
exec "$shared/td-review" pr "${compared[@]}" "$@"
GUEST

vm=td-review-run-$$
note "starting a virtual machine for $head ($(git rev-parse --short "$commit"))"
note "what TD-Review warns about \"this machine\" is meant for the virtual one, not for this Mac"
tart clone "$GOLDEN" "$vm"
start
# Code in there can also just never end.
perl -e 'my ($seconds, $late) = splice @ARGV, 0, 2; sleep $seconds; open my $file, ">", $late; exec @ARGV' \
    $((LIMIT_MINUTES * 60)) "$work/late" tart stop "$vm" >/dev/null 2>&1 &
watch=$!
status=0
{ tart exec "$vm" /bin/bash "$shared/guest.sh" "$shared" "$folder" "$head" "$base" ${options[@]+"${options[@]}"} 2>&3 \
    | printable; } 3> >(printable >&2) || status=$?
if [[ -e $work/late ]]; then
    note "error: no complete report after $LIMIT_MINUTES minutes (LIMIT_MINUTES)"
    exit 1
fi
case $status in
    0 | 2 | 3) exit "$status" ;;
    *) note "error: the virtual machine or what ran in it broke off ($status), so there is no complete report"; exit 1 ;;
esac
