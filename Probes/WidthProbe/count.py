#!/usr/bin/env python3
"""E101's width probe: per event stream, the test functions that had started and not ended when the
process died (suite records left out), split into async, sync and the trap. Run with python3 -I."""
import json
import sys


def in_flight(path):
    functions, started, ended = set(), set(), set()
    with open(path) as stream:
        for line in stream:
            record = json.loads(line)
            payload = record["payload"]
            if record["kind"] == "test" and payload["kind"] == "function":
                functions.add(payload["id"])
            elif record["kind"] == "event" and payload["kind"] == "testStarted":
                started.add(payload["testID"])
            elif record["kind"] == "event" and payload["kind"] == "testEnded":
                ended.add(payload["testID"])
    running = sorted(test for test in functions & started if test not in ended)
    return (
        len(functions), len(running), sum("AsyncCrowd" in test for test in running),
        sum("SyncCrowd" in test for test in running), any("zTrap" in test for test in running),
    )


print("| Capture | Functions | Running at the crash | Async | Sync | Trap running |")
print("|---|---|---|---|---|---|")
for path in sys.argv[1:]:
    total, running, asynchronous, synchronous, trap = in_flight(path)
    name = path.rsplit("/", 1)[-1]
    print(f"| {name} | {total} | {running} | {asynchronous} | {synchronous} | {'yes' if trap else 'no'} |")
