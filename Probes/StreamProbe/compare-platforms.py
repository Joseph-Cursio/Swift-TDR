"""OQ-11: compares two capture directories' event streams record by record.

Usage: python3 -I compare-platforms.py <captures A> <captures B>

Records are compared as multisets after removing what differs between any two runs: instants,
durations in messages, and the order of parallel events. Backtraces are left out of the comparison
(a frame is only an address), and their lengths are printed per side instead.
Prints, per stream, the records only one side has, then the key paths each version carries.
"""
import collections
import json
import os
import re
import sys

STREAMS = ["stream-6.4", "stream-6.3", "stream-0", "crash-6.4", "helper-1", "helper-6.2", "helper-99"]


def normalised(value, key=""):
    if key == "instant":
        return "<instant>"
    if key == "_backtrace":
        return "<backtrace>" if value else "<empty backtrace>"
    if isinstance(value, dict):
        return {k: normalised(v, k) for k, v in value.items()}
    if isinstance(value, list):
        return [normalised(v) for v in value]
    if isinstance(value, str):
        return re.sub(r"\d+\.\d+ seconds", "<seconds>", value)
    return value


def key_paths(value, prefix=""):
    if isinstance(value, dict):
        for key, child in value.items():
            yield prefix + key
            yield from key_paths(child, prefix + key + ".")
    elif isinstance(value, list):
        for child in value:
            yield from key_paths(child, prefix + "[].")


def backtrace_lengths(side):
    traces = [r["payload"].get("issue", {}).get("_backtrace") for r in side if r["kind"] == "event"]
    return sorted(len(trace) for trace in traces if trace is not None)


def records(directory, name):
    with open(os.path.join(directory, name + ".jsonl"), encoding="utf-8") as lines:
        return [json.loads(line) for line in lines if line.strip()]


def main():
    first, second = sys.argv[1:3]
    paths = {}
    for name in STREAMS:
        sides = [records(directory, name) for directory in (first, second)]
        counts = [collections.Counter(json.dumps(normalised(r), sort_keys=True, ensure_ascii=False) for r in side)
                  for side in sides]
        paths[name] = [set(p for r in side for p in key_paths(r)) for side in sides]
        only = [counts[0] - counts[1], counts[1] - counts[0]]
        print("%s: %d and %d records, %d only in A, %d only in B; key paths %s"
              % (name, len(sides[0]), len(sides[1]), sum(only[0].values()), sum(only[1].values()),
                 "the same" if paths[name][0] == paths[name][1] else "DIFFER"))
        for label, side in zip("AB", only):
            for text, count in sorted(side.items()):
                print("  only %s x%d %s" % (label, count, text))
        for label, extra in (("A", paths[name][0] - paths[name][1]), ("B", paths[name][1] - paths[name][0])):
            if extra:
                print("  key paths only in %s: %s" % (label, ", ".join(sorted(extra))))
        lengths = [backtrace_lengths(side) for side in sides]
        if any(lengths):
            print("  backtrace frames per issue: A %s; B %s" % tuple(lengths))
    print()
    print("Key paths version 0 has and 6.4 lacks (B): " + ", ".join(sorted(paths["stream-0"][1] - paths["stream-6.4"][1])))
    print("Key paths 6.4 has and version 0 lacks (B): " + ", ".join(sorted(paths["stream-6.4"][1] - paths["stream-0"][1])))
    print("Key paths 6.4 has and 6.3 lacks (B): " + ", ".join(sorted(paths["stream-6.4"][1] - paths["stream-6.3"][1])))
    print("Key paths 6.3 has and 6.4 lacks (B): " + ", ".join(sorted(paths["stream-6.3"][1] - paths["stream-6.4"][1])))


main()
