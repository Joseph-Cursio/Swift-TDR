"""snapshot.py: excess.sh's helpers (#20, NFR-19).

    python3 -I snapshot.py list DIR OUT.tsv      every file and symbolic link under DIR: relative path <TAB>
                                                 allocated bytes (st_blocks x 512, lstat, not followed)
    python3 -I snapshot.py compare A.tsv B.tsv   what B holds beyond A: totals, the difference by the first
                                                 three path components, and the 40 largest files B has that
                                                 A lacks or that grew

Allocated bytes count an APFS clone in full, as du does. Paths are compared as bytes.
"""
import os
import sys
from collections import defaultdict


def listing(root, out):
    with open(out, "wb") as handle:
        for directory, names, files in os.walk(os.fsencode(root)):
            for name in files + [n for n in names if os.path.islink(os.path.join(directory, n))]:
                path = os.path.join(directory, name)
                size = os.lstat(path).st_blocks * 512
                handle.write(os.path.relpath(path, os.fsencode(root)) + b"\t" + str(size).encode() + b"\n")


def read(path):
    sizes = {}
    with open(path, "rb") as handle:
        for line in handle:
            name, _, size = line.rstrip(b"\n").rpartition(b"\t")
            sizes[name] = int(size)
    return sizes


def mib(size):
    return "%.1f" % (size / 1048576)


def compare(first, second):
    a, b = read(first), read(second)
    print("A %s: %d files, %s MiB" % (first, len(a), mib(sum(a.values()))))
    print("B %s: %d files, %s MiB" % (second, len(b), mib(sum(b.values()))))
    print("B - A: %s MiB; files only in B: %d (%s MiB); only in A: %d (%s MiB)" % (
        mib(sum(b.values()) - sum(a.values())),
        len(b.keys() - a.keys()), mib(sum(b[k] for k in b.keys() - a.keys())),
        len(a.keys() - b.keys()), mib(sum(a[k] for k in a.keys() - b.keys()))))
    common = a.keys() & b.keys()
    grew = sum(1 for k in common if b[k] > a[k])
    shrank = sum(1 for k in common if b[k] < a[k])
    print("common files: %d; B - A over them: %s MiB (grown %d, shrunk %d)" % (
        len(common), mib(sum(b[k] - a[k] for k in common)), grew, shrank))
    groups = defaultdict(int)
    for name in a.keys() | b.keys():
        groups[b"/".join(name.split(b"/")[:3])] += b.get(name, 0) - a.get(name, 0)
    print("\nB - A by the first three path components (|difference| >= 0.1 MiB), largest first:")
    for name, delta in sorted(groups.items(), key=lambda item: -abs(item[1])):
        if abs(delta) >= 104858:
            print("  %8s MiB  %s" % (mib(delta), os.fsdecode(name)))
    grown = sorted(((b[k] - a.get(k, 0), k) for k in b if b[k] > a.get(k, 0)), reverse=True)[:40]
    print("\nThe 40 largest files B lacks in A or holds larger:")
    for delta, name in grown:
        print("  %8s MiB  %s%s" % (mib(delta), os.fsdecode(name), "" if name in a else "  (new)"))


if __name__ == "__main__":
    if sys.argv[1] == "list":
        listing(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "compare":
        compare(sys.argv[2], sys.argv[3])
    else:
        sys.exit("usage: snapshot.py list DIR OUT.tsv | compare A.tsv B.tsv")
