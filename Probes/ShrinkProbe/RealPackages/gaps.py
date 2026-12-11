"""Silences and test durations in revid's arm streams (#18, SW-20).

python3 -I gaps.py OUT_SLUG_DIR [PROPS_TSV]

OUT_SLUG_DIR is a pbt-vm.sh (or pbt-revid-vm.sh) result directory: revid-streams/<arm>/runs/<n>/events.jsonl,
and props.tsv: PROPS_TSV, or the directory's own when there is one. A property test is matched on props.py's
name and file, since several suites share names such as `silencio`. For every events.jsonl it prints:

- the longest silence: the most seconds between two consecutive events (the watchdog's view of a Swift
  Testing process that writes nothing else, E16);
- the longest test, testStarted to testEnded, or for a test that never ended to the next target's
  runStarted (reds.cut_off); one in the file's last run reads to the stream's last event, marked
  "(unended, last run)", which does not bound it; suites are not tests here;
- the longest property test.

Then the maxima over all streams.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from reds import cut_off  # noqa: E402


def function(test):
    """The function base name of a test ID (`Module.Suite/name(a:)/File.swift:1:2`), or None for a suite."""
    part = next((p for p in (test or "").split("/") if "(" in p), None)
    return part.split("(")[0].split(".")[-1] if part else None


def key(test):
    """(function base name, file basename) of a test ID, as props.tsv names a property test; None for a suite."""
    name = function(test)
    file = (test or "").split("/")[-1].split(":")[0]
    return (name, file) if name else None


def events(path):
    for line in open(path, encoding="utf-8", errors="replace"):
        try:
            record = json.loads(line)
        except ValueError:
            continue
        if record.get("kind") != "event":
            continue
        payload = record.get("payload", {})
        instant = payload.get("instant", {}).get("since1970")
        if instant is not None:
            yield instant, payload.get("kind"), payload.get("testID")


def main():
    root = sys.argv[1]
    props = set()
    names = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "props.tsv")
    if os.path.exists(names):
        props = {(fields[0], os.path.basename(fields[1]))
                 for fields in (line.split("\t") for line in open(names) if not line.startswith("#"))
                 if len(fields) > 1}
    rows = []
    base = os.path.join(root, "revid-streams")
    for arm in sorted(os.listdir(base)) if os.path.isdir(base) else []:
        runs = os.path.join(base, arm, "runs")
        for run in sorted(os.listdir(runs), key=lambda n: int(n) if n.isdigit() else n):
            path = os.path.join(runs, run, "events.jsonl")
            if not os.path.exists(path):
                continue
            stream = sorted(events(path), key=lambda e: e[0])
            if not stream:
                continue
            gap = max((b[0] - a[0] for a, b in zip(stream, stream[1:])), default=0.0)
            started, durations = {}, []
            for instant, kind, test in stream:
                if function(test) is None:
                    continue
                if kind == "testStarted":
                    started[test] = instant
                elif kind in ("testEnded", "testSkipped") and test in started:
                    durations.append((instant - started.pop(test), test))
            starts = [instant for instant, kind, _ in stream if kind == "runStarted"]
            for test, instant in started.items():
                end, bounded = cut_off(instant, starts, stream[-1][0])
                durations.append((end - instant, test + (" (unended)" if bounded else " (unended, last run)")))
            longest = max(durations, default=(0.0, ""))
            prop = max((d for d in durations if key(d[1].split(" (unended")[0]) in props), default=(0.0, ""))
            rows.append((arm, run, gap, longest, prop))
    for arm, run, gap, longest, prop in rows:
        print("%s\t%s\tgap %.1f\tlongest %.1f %s\tproperty %.1f %s" % (arm, run, gap, *longest, *prop))
    if rows:
        gap = max(rows, key=lambda r: r[2])
        longest = max(rows, key=lambda r: r[3][0])
        prop = max(rows, key=lambda r: r[4][0])
        print("max gap %.1f (%s run %s)" % (gap[2], gap[0], gap[1]))
        print("max test %.1f (%s run %s: %s)" % (longest[3][0], longest[0], longest[1], longest[3][1]))
        print("max property test %.1f (%s run %s: %s)" % (prop[4][0], prop[0], prop[1], prop[4][1]))
        print("streams %d" % len(rows))


if __name__ == "__main__":
    main()
