"""Per-test results from a Swift Testing event stream (#18, SW-20).

python3 -I durations.py EVENTS.jsonl [NAMES]

One line per test function the stream lists (suites are not): name<TAB>status<TAB>seconds<TAB>id.
status: `passed` (a testEnded and no issue), `failed` (a testEnded and at least one `issueRecorded`
that is not a known issue or a warning), `running` (a testStarted and no testEnded: the process was
stopped or died), `skipped` (testSkipped), `not-started`. seconds: testStarted to testEnded, or for
`running` to the next runStarted after it. A file holds one run per test target, one process after
another, so a test cut short by its process stopped before the next run started (pbt-vm.sh's first run
measured to the file's last event and overstated these; reds.py's cut_off is the same bound). A test in
the file's last run has no next run: it reads to the stream's last event, which does not bound it (0 when
it started last and stayed silent, as a shrink does); the run's wall time against its cap bounds it.
NAMES, when given, is a file of function base names (props.py's first column) and limits the output to
those functions. A function name is the part of `name` before `(`.
"""

import json
import sys


def read(path):
    names, started, ended, issues, skipped = {}, {}, {}, {}, set()
    last, runs = None, []
    with open(path, "rb") as handle:
        for raw in handle:
            try:
                record = json.loads(raw)
            except ValueError:
                continue
            payload = record.get("payload", {})
            if record.get("kind") == "test":
                if payload.get("kind") == "function":
                    names[payload["id"]] = payload.get("name", "")
                continue
            at = payload.get("instant", {}).get("absolute")
            if at is not None:
                last = at if last is None else max(last, at)
            test, kind = payload.get("testID"), payload.get("kind")
            if kind == "runStarted" and at is not None:
                runs.append(at)
            if test is None:
                continue
            if kind == "testStarted":
                started.setdefault(test, at)
            elif kind == "testEnded":
                ended[test] = at
            elif kind == "testSkipped":
                skipped.add(test)
            elif kind == "issueRecorded":
                issue = payload.get("issue", {})
                if issue.get("isKnown") or issue.get("severity") == "warning":
                    continue
                issues[test] = issues.get(test, 0) + 1
    rows = []
    for test, name in sorted(names.items()):
        base = name.split("(")[0]
        if test in ended and test in started:
            status = "failed" if issues.get(test) else "passed"
            seconds = ended[test] - started[test]
        elif test in started:
            later = [at for at in runs if at > started[test]]
            end = (min(later) if later else last) if last is not None else started[test]
            status, seconds = "running", end - started[test]
        elif test in skipped:
            status, seconds = "skipped", 0.0
        else:
            status, seconds = "not-started", 0.0
        rows.append((base, status, seconds, test))
    return rows


def main():
    rows = read(sys.argv[1])
    keep = None
    if len(sys.argv) > 2:
        with open(sys.argv[2]) as handle:
            keep = {line.split("\t")[0].strip() for line in handle if line.strip()}
    for base, status, seconds, test in rows:
        if keep is None or base in keep:
            print("%s\t%s\t%.3f\t%s" % (base, status, seconds, test))


if __name__ == "__main__":
    main()
