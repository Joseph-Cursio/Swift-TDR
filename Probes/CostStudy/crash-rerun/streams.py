"""What a Swift Testing channel file says about the planted test's target (#19), read without revid.

python3 -I streams.py segment EVENTS.jsonl    # one line: key=value pairs for the planted test's segment
python3 -I streams.py arm ARM_DIR             # the same for the arm's first runs/N/events.jsonl that
                                              # lists the planted test (its full run), plus N

Under `--build-system swiftbuild` one `swift test` writes one segment per test target into its channel
file, each opened by `runStarted` (SW-19). The planted test's segment is the one whose `test` records
include a function named `revidCrashProbe()`; a segment's `test` records come just before its
`runStarted`, so a `test` record or a `runStarted` after a `runStarted` opens the next segment. Over that segment's function records (suites are not
counted): listed, skipped (a `testSkipped` event), started (a `testStarted`), ended (a `testEnded`),
running = started and not ended, not_started = listed - skipped - started; `run_ended` says whether the
segment has its `runEnded` (a crashed process leaves none); `seconds` runs from `runStarted` to the
segment's last event (its `runEnded` when it has one); `planted_started` / `planted_ended` give the
planted test's own seconds after `runStarted` (empty when absent). Lines that do not parse are counted
as `unparsed`.
"""

import json
import os
import re
import sys

PLANTED = "revidCrashProbe()"


def segments(path):
    current, has_run = None, False
    unparsed = 0
    with open(path, "rb") as handle:
        for raw in handle:
            try:
                record = json.loads(raw)
            except ValueError:
                unparsed += 1
                continue
            payload = record.get("payload", {})
            opens = record.get("kind") == "test" or payload.get("kind") == "runStarted"
            if current is not None and opens and has_run:
                yield current, unparsed
                current = None
            if current is None:
                current, has_run = [], False
            if record.get("kind") == "event" and payload.get("kind") == "runStarted":
                has_run = True
            current.append(record)
    if current is not None:
        yield current, unparsed


def instant(payload):
    return payload.get("instant", {}).get("absolute")


def describe(records, unparsed):
    functions = {}
    skipped, started, ended = set(), {}, {}
    start = last = None
    run_ended = False
    for record in records:
        payload = record.get("payload", {})
        if record.get("kind") == "test":
            if payload.get("kind") == "function":
                functions[payload["id"]] = payload.get("name")
            continue
        kind = payload.get("kind")
        at = instant(payload)
        if at is not None:
            last = at if last is None else max(last, at)
        if kind == "runStarted" and start is None:
            start = at
        elif kind == "runEnded":
            run_ended = True
        test = payload.get("testID")
        if test is None:
            continue
        if kind == "testSkipped":
            skipped.add(test)
        elif kind == "testStarted":
            started.setdefault(test, at)
        elif kind == "testEnded":
            ended.setdefault(test, at)
    listed = set(functions)
    began = listed & set(started)
    done = listed & set(ended)
    planted = [t for t, name in functions.items() if name == PLANTED]
    rel = lambda table: (
        "%.3f" % (table[planted[0]] - start) if planted and planted[0] in table and start is not None else "")
    return {
        "listed": len(listed),
        "skipped": len(listed & skipped),
        "started": len(began),
        "ended": len(done),
        "running": len(began - done),
        "not_started": len(listed - skipped - began),
        "run_ended": int(run_ended),
        "seconds": "%.3f" % (last - start) if start is not None and last is not None else "",
        "planted_started": rel(started),
        "planted_ended": rel(ended),
        "unparsed": unparsed,
    }, bool(planted)


def segment(path):
    for records, unparsed in segments(path):
        facts, has_planted = describe(records, unparsed)
        if has_planted:
            return facts
    return None


def line(facts):
    return " ".join("%s=%s" % (k, v) for k, v in facts.items())


def main():
    mode, target = sys.argv[1], sys.argv[2]
    if mode == "segment":
        facts = segment(target)
        if facts is None:
            sys.exit("no segment lists %s in %s" % (PLANTED, target))
        print(line(facts))
    elif mode == "arm":
        runs = os.path.join(target, "runs")
        numbers = sorted(int(n) for n in os.listdir(runs) if re.fullmatch(r"[0-9]+", n)) if os.path.isdir(runs) else []
        for n in numbers:
            path = os.path.join(runs, str(n), "events.jsonl")
            if os.path.isfile(path):
                facts = segment(path)
                if facts is not None:
                    print("run=%d %s" % (n, line(facts)))
                    return
        sys.exit("no runs/N/events.jsonl under %s lists %s" % (target, PLANTED))
    else:
        sys.exit("mode is segment or arm")


if __name__ == "__main__":
    main()
