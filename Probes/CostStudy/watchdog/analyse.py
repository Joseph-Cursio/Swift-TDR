"""SW-20's watchdog on apple/swift-homomorphic-encryption #291: what guest.sh's results show.

python3 -I Probes/CostStudy/watchdog/analyse.py RESULTS [WATCHDOG]

RESULTS is the out directory guest.sh (and guest2.sh, round 2; guest3.sh, round 3) filled. WATCHDOG (default 120) is the inactivity limit to test the
plain run against. Prints markdown:
- the plain run: whether it finished, its length, each test function's duration (testStarted to
  testEnded), and every silence in the event stream longer than WATCHDOG, with the tests running through it;
- the CPU samples: the test helper's %CPU and threads over the run;
- revid's run: its seconds, each arm's cells by outcome, its EX-9 reruns, and every row whose cell in an
  arm is TIMEOUT, with that test's plain duration and outcome;
- round 3: the tests the E110 revid left UNATTRIBUTED, run together and each alone.
The event stream is what this probe measures, not what revid's watchdog sees: under swiftbuild SwiftPM
writes the stream and the console only when `swift test` exits, so revid's watchdog sees only helper
processes starting and exiting (README, stream-grow.sh). A silence here is how long a no-progress
watchdog would wait.
"""

import collections
import json
import os
import statistics
import sys


def events(path):
    """(instant, kind, testID) for every event record, plus the test functions' ids and display names."""
    out, functions = [], {}
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line:
            continue
        record = json.loads(line)
        payload = record.get("payload", {})
        if record.get("kind") == "test" and payload.get("kind") == "function":
            functions[payload["id"]] = payload.get("displayName") or payload.get("name")
        elif record.get("kind") == "event":
            out.append((payload["instant"]["absolute"], payload["kind"], payload.get("testID")))
    out.sort(key=lambda event: event[0])
    return out, functions


def key_of(test_id):
    """A plain test ID without its trailing source location: Module.Suite/.../name()."""
    head, _, tail = test_id.rpartition("/")
    return head if ".swift:" in tail else test_id


def row_key(key):
    return key["module"] + "." + "/".join(list(key.get("suite_path", [])) + [key["name"]])


def plain(results, limit, name="plain-events.jsonl", title="The plain run", quiet=False):
    if quiet:
        stdout, sys.stdout = sys.stdout, open(os.devnull, "w")
        try:
            return plain(results, limit, name, title)
        finally:
            sys.stdout.close()
            sys.stdout = stdout
    path = os.path.join(results, name)
    if not os.path.exists(path):
        print(f"No {name}.\n")
        return {}
    stream, functions = events(path)
    if not stream:
        print(f"{name} is empty.\n")
        return {}
    start = stream[0][0]
    begun, durations, outcome = {}, {}, collections.defaultdict(lambda: "pass")
    for instant, kind, test in stream:
        if test not in functions:
            continue
        if kind == "testStarted":
            begun[test] = instant
        elif kind == "testEnded" and test in begun:
            durations[test] = instant - begun[test]
        elif kind == "issueRecorded":
            outcome[test] = "issue"
    finished = any(kind == "runEnded" for _, kind, _ in stream)
    span = stream[-1][0] - start
    print(f"## {title}\n")
    print(f"- {'Finished' if finished else 'Did not finish (capped)'}; events span {span:.0f} s; "
          f"{len(functions)} test functions, {len(durations)} ended, "
          f"{sum(1 for t in begun if t not in durations)} started and never ended.")
    if durations:
        values = sorted(durations.values())
        long = [t for t, d in durations.items() if d > limit]
        print(f"- Test durations: median {statistics.median(values):.2f} s, max {values[-1]:.1f} s; "
              f"{len(long)} over {limit:.0f} s; {sum(durations.values()) / 3600:.2f} h in all.")
    gaps = []
    for (a, _, _), (b, _, _) in zip(stream, stream[1:]):
        if b - a > limit:
            running = [t for t, s in begun.items() if s <= a and (t not in durations or s + durations[t] >= b)]
            gaps.append((a - start, b - a, running))
    print(f"- Silences in the event stream longer than {limit:.0f} s: {len(gaps)}"
          + (f", the longest {max(g[1] for g in gaps):.0f} s." if gaps else "."))
    if gaps:
        print("\n| Starts at (s) | Silence (s) | Tests running through it |\n|---|---|---|")
        for at, length, running in gaps:
            names = ", ".join(f"`{key_of(t)}`" for t in sorted(running)) or "none"
            print(f"| {at:.0f} | {length:.0f} | {names} |")
    if durations:
        print(f"\n### Test functions over {limit:.0f} s\n\n| Test | Seconds | Outcome |\n|---|---|---|")
        for test, seconds in sorted(durations.items(), key=lambda item: -item[1]):
            if seconds > limit:
                print(f"| `{key_of(test)}` | {seconds:.1f} | {outcome[test]} |")
    print("")
    return {key_of(t): (d, outcome[t]) for t, d in durations.items()}


def cpu(results, name="cpu.tsv", title="the plain run"):
    path = os.path.join(results, name)
    if not os.path.exists(path):
        return
    rows = [line.rstrip("\n").split("\t") for line in open(path, encoding="utf-8") if line.strip()]
    if not rows:
        return
    print(f"## CPU during {title} (every 30 s; shown every 5 minutes)\n")
    print("| Seconds | Load | Helpers: %CPU / threads |\n|---|---|---|")
    for index, row in enumerate(rows):
        if index % 10 == 0 or index == len(rows) - 1:
            helpers = " ".join(f"{h.split(':')[1]} / {h.split(':')[2]}" for h in row[2].split() if h.count(":") == 2)
            print(f"| {float(row[0]):.0f} | {row[1]} | {helpers or '—'} |")
    print("")


def revid(results, durations, limit):
    path = os.path.join(results, "report-default.json")
    timings = {}
    if os.path.exists(os.path.join(results, "timings.tsv")):
        for line in open(os.path.join(results, "timings.tsv"), encoding="utf-8"):
            step, seconds, status, before = line.rstrip("\n").split("\t")
            timings[step] = (float(seconds), int(status), float(before))
    print("## revid pr --tier 2\n")
    print("- Steps (seconds, exit status, load before): "
          + "; ".join(f"{step} {s:.1f} s, exit {st}, load {b}" for step, (s, st, b) in timings.items()) + ".")
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        print("- No report.\n")
        return
    report = json.load(open(path, encoding="utf-8"))
    timing = report.get("timing") or {}
    for arm in timing.get("arms", []):
        tests = sum(t["seconds"] for t in arm.get("tests", []))
        print(f"- {arm['arm']}: {arm['seconds']:.0f} s; first runs {tests:.0f} s; EX-9 reruns "
              f"{arm['reruns']['times']} ({arm['reruns']['seconds']:.0f} s); repeats {arm['repeats']['times']}.")
    for arm in report["header"].get("arms", []):
        print(f"- {arm['arm']} status {arm.get('status')}; isolated reruns {arm.get('isolated_reruns')}.")
    for warning in report["header"].get("warnings", []):
        print(f"- Warning: {warning}")
    kinds = {arm: collections.Counter() for arm in ("R00", "R01", "R10", "R11")}
    timeouts = []
    for row in report["rows"]:
        key = row.get("head_id") or row.get("base_id") or row.get("id")
        for arm, cell in row["cells"].items():
            kind = cell["outcome"]["kind"]
            kinds[arm][kind] += 1
            if kind == "TIMEOUT":
                timeouts.append((arm, row_key(key), cell["outcome"].get("reason", "")))
    print("\n| Arm | Cells by outcome |\n|---|---|")
    for arm, counter in kinds.items():
        print(f"| {arm} | {', '.join(f'{k} {n}' for k, n in sorted(counter.items()))} |")
    print(f"\n### TIMEOUT cells ({len(timeouts)})\n\n| Arm | Test | No-watchdog run | Reason |\n|---|---|---|---|")
    for arm, test, reason in sorted(timeouts, key=lambda t: (t[1], t[0])):
        seen = durations.get(test)
        shown = f"{seen[0]:.1f} s, {seen[1]} ({seen[2]})" if seen else "no stream"
        print(f"| {arm} | `{test}` | {shown} | {reason} |")
    passing_long = sum(1 for _, test, _ in timeouts if test in durations and durations[test][1] == "pass")
    print(f"\nTIMEOUT cells whose test passed in a run without revid's watchdog: {passing_long} of {len(timeouts)}"
          f" (watchdog {limit:.0f} s).\n")


def round3(results, limit):
    """Round 3 (guest3.sh): the tests the E110 revid left UNATTRIBUTED, together, then each alone, no watchdog."""
    name = "rest-together-events.jsonl"
    if not os.path.exists(os.path.join(results, name)):
        return
    plain(results, limit, name, "Round 3: the tests R00 left UNATTRIBUTED, together, no watchdog")
    stream, _ = events(os.path.join(results, name))
    gap = max((b[0] - a[0] for a, b in zip(stream, stream[1:])), default=0)
    print(f"- The longest gap between two events of the together run: {gap:.1f} s.\n")
    steps = {}
    if os.path.exists(os.path.join(results, "timings3.tsv")):
        for line in open(os.path.join(results, "timings3.tsv"), encoding="utf-8"):
            step, seconds, status, _ = line.rstrip("\n").split("\t")
            steps[step] = (float(seconds), int(status))
    alone = os.path.join(results, "rest-alone.txt")
    if not os.path.exists(alone):
        return
    print("### Each alone (one `swift test` each)\n\n| Test | Test duration (s) | `swift test` (s) | Exit |\n|---|---|---|---|")
    for line in open(alone, encoding="utf-8"):
        number, pattern = line.rstrip("\n").split("\t")
        durations = plain(results, limit, f"rest-alone-{number}-events.jsonl", "", quiet=True)
        shown = ", ".join(f"{seconds:.1f}" for seconds, _ in durations.values()) or "no stream"
        seconds, status = steps.get(f"rest-alone-{number}", (0.0, -1))
        test = pattern.replace("\\", "").rstrip("(")
        print(f"| `{test}` | {shown} | {seconds:.1f} | {status} |")
    print("")


def main(argv):
    results = argv[0]
    limit = float(argv[1]) if len(argv) > 1 else 120.0
    print(f"# SW-20's watchdog on apple/swift-homomorphic-encryption #291\n")
    print("Generated by `python3 -I Probes/CostStudy/watchdog/analyse.py` from guest.sh's results.\n")
    durations = {test: (*seen, "round 1 plain") for test, seen in plain(results, limit).items()}
    cpu(results)
    slow_name, slow_title = "slow-events.jsonl", "Round 2: the six TIMEOUT tests in debug, no watchdog"
    if os.path.exists(os.path.join(results, slow_name)):
        for test, seen in plain(results, limit, slow_name, slow_title, quiet=True).items():
            durations.setdefault(test, (*seen, "round 2 debug"))
    revid(results, durations, limit)
    release = "Round 2: release (upstream CI's configuration)"
    steps = {}
    if os.path.exists(os.path.join(results, "timings2.tsv")):
        for line in open(os.path.join(results, "timings2.tsv"), encoding="utf-8"):
            step, _, status, _ = line.rstrip("\n").split("\t")
            steps[step] = int(status)
    if steps.get("release-build", 0) != 0:
        release += f" (its build exited {steps['release-build']}; only the test targets it built ran)"
    for name, title in ((slow_name, slow_title), ("release-events.jsonl", release)):
        if os.path.exists(os.path.join(results, name)):
            plain(results, limit, name, title)
    if os.path.exists(os.path.join(results, "cpu-slow.tsv")):
        cpu(results, "cpu-slow.tsv", "round 2's debug run")
    round3(results, limit)


if __name__ == "__main__":
    main(sys.argv[1:])
