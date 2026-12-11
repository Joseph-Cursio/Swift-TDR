"""Every red property test of pbt-vm.sh's mutants, by full test ID, with its shrink and alone run (#18, SW-20).

python3 -I reds.py OUT

For every mutant with a red property (out/<slug>/m<N>.jsonl): one line per property test that was red in the
mutant's run (failed, or still running when the process ended) and not red in the green run. A property test
is props.py's: its function name and file (props.tsv) match the test ID; tests that only share a base name
with one (`--filter` and alone.tsv match on base names) are left out. Columns: slug, mutant, test ID, status
and seconds in the mutant's run (`running`: to the next target's runStarted, `cut_off`), the shrink's accepted
steps from swift-property-based's "(shrunk down from … after N iterations)" message (`-` when the failure
names an input without shrinking it: an empty shrinker such as `Shrink.None`, or an input already minimal;
blank when nothing failed), then, when its name ran alone (m<N>.alone.<name>.jsonl), its own status and
seconds there and the alone run's wall seconds and exit code (alone.tsv), and for a `running` test what bounds
it in the mutant's run and alone: `next-run`, or `run-wall` when it was in its file's last run and only the
run's wall time (mutants.tsv's test seconds, alone.tsv's wall) bounds it. Then the counts and maxima.
"""

import json
import os
import re
import statistics
import sys

STEPS = re.compile(r"after (\d+) iterations?\)")


def cut_off(start, run_starts, last):
    """When a test that never ended stopped running, at the latest, and whether that is a bound.

    A stream file holds one Swift Testing run per test target, one process after another (swiftbuild runs
    the targets serially), so a test still running when its process died stopped before the next run
    started: (the first runStarted after its own start, True). When no run follows, the test was in the
    file's last run and the stream cannot bound it: (the stream's last event, False); only the run's wall
    time bounds it then.
    """
    later = [at for at in run_starts if at > start]
    return (min(later), True) if later else (last, False)


def stream(path):
    """test ID -> [name, file basename, status, seconds, steps, bounded].

    bounded is False only for a `running` test in the file's last run (cut_off): its seconds run to the
    stream's last event, which does not bound it.
    """
    names, started, ended, failed, steps, skipped, last, runs = {}, {}, {}, set(), {}, set(), None, []
    for raw in open(path, "rb"):
        try:
            record = json.loads(raw)
        except ValueError:
            continue
        payload = record.get("payload", {})
        if record.get("kind") == "test":
            if payload.get("kind") == "function":
                location = payload.get("sourceLocation", {})
                names[payload["id"]] = (payload.get("name", "").split("(")[0],
                                        os.path.basename(location.get("fileID", "")))
            continue
        at = payload.get("instant", {}).get("absolute")
        if at is not None:
            last = at if last is None else max(last, at)
        test, kind = payload.get("testID"), payload.get("kind")
        if kind == "runStarted" and at is not None:
            runs.append(at)
        elif kind == "testStarted":
            started.setdefault(test, at)
        elif kind == "testEnded":
            ended[test] = at
        elif kind == "testSkipped":
            skipped.add(test)
        elif kind == "issueRecorded":
            issue = payload.get("issue", {})
            if issue.get("isKnown") or issue.get("severity") == "warning":
                continue
            failed.add(test)
            text = " ".join(m.get("text", "") for m in payload.get("messages", []))
            found = [int(n) for n in STEPS.findall(text)]
            if found:
                steps[test] = max(steps.get(test) or 0, max(found))
            elif "Failure occured with input" in text:
                steps.setdefault(test, None)
    out = {}
    for test, (name, base) in names.items():
        bounded = True
        if test in ended and test in started:
            status, seconds = ("failed" if test in failed else "passed"), ended[test] - started[test]
        elif test in started:
            end, bounded = cut_off(started[test], runs, last) if last is not None else (started[test], False)
            status, seconds = "running", end - started[test]
        else:
            status, seconds = ("skipped" if test in skipped else "not-started"), 0.0
        mark = "" if test not in steps else ("-" if steps[test] is None else str(steps[test]))
        out[test] = [name, base, status, seconds, mark, bounded]
    return out


def tsv(path):
    if not os.path.exists(path):
        return []
    return [line.rstrip("\n").split("\t") for line in open(path) if line.strip() and not line.startswith("#")]


def main():
    root = sys.argv[1]
    lines = []
    for slug in sorted(os.listdir(root)):
        o = os.path.join(root, slug)
        if not os.path.exists(os.path.join(o, "mutants.tsv")):
            continue
        props = {(p[0], os.path.basename(p[1])) for p in tsv(os.path.join(o, "props.tsv"))}
        green_red = {line.strip() for line in open(os.path.join(o, "green-red.txt"))} \
            if os.path.exists(os.path.join(o, "green-red.txt")) else set()
        alone_rows = {(a[0], a[1]): a for a in tsv(os.path.join(o, "alone.tsv"))}
        for mutant in (m[0] for m in tsv(os.path.join(o, "mutants.tsv")) if m[5] == "red"):
            run = stream(os.path.join(o, mutant + ".jsonl"))
            walls = {m[0]: m[7] for m in tsv(os.path.join(o, "mutants.tsv")) if len(m) > 7}
            for test, (name, base, status, seconds, steps, bounded) in sorted(run.items()):
                if status not in ("failed", "running") or (name, base) not in props or name in green_red:
                    continue
                alone = ["", "", "", "", ""]
                path = os.path.join(o, "%s.alone.%s.jsonl" % (mutant, name))
                if os.path.exists(path):
                    mine = stream(path).get(test)
                    row = alone_rows.get((mutant, name))
                    alone = [mine[2] if mine else "none", "%.3f" % mine[3] if mine else "",
                             row[6] if row else "", row[7] if row else "",
                             ("next-run" if mine[5] else "run-wall") if mine and mine[2] == "running" else ""]
                bound = ("next-run" if bounded else "run-wall " + walls.get(mutant, "?")) if status == "running" else ""
                lines.append([slug, mutant, test, status, "%.3f" % seconds, steps] + alone[:4] + [bound, alone[4]])
    for line in lines:
        print("\t".join(line))
    failed = [l for l in lines if l[3] == "failed"]
    shrank = [l for l in failed if l[5] not in ("", "-")]
    print("red property test IDs: %d (%d failed, %d running when their process ended), in %d mutants"
          % (len(lines), len(failed), len(lines) - len(failed), len({(l[0], l[1]) for l in lines})))
    print("failures in %d mutants" % len({(l[0], l[1]) for l in failed}))
    running = [l for l in lines if l[3] == "running"]
    near = [l for l in running if l[10] == "next-run"]
    far = [l for l in running if l[10].startswith("run-wall")]
    if near:
        worst = max(near, key=lambda l: float(l[4]))
        print("running, bounded by the next target's runStarted: %d; longest %s s (%s %s %s)"
              % (len(near), worst[4], worst[0], worst[1], worst[2]))
    if far:
        print("running in their file's last run, bounded only by the run's wall: %d, in %s"
              % (len(far), ", ".join("%s %s (wall %s s)" % (s, m, w) for s, m, w in
                                    sorted({(l[0], l[1], l[10].split()[1]) for l in far}))))
    if failed:
        worst = max(failed, key=lambda l: float(l[4]))
        print("failed: longest in the mutant's run %s s (%s %s %s)" % (worst[4], worst[0], worst[1], worst[2]))
        print("failed with accepted shrink steps: %d; steps median %s, max %d; no step (unshrunk input): %d;"
              " no input named: %d" % (len(shrank), statistics.median(int(l[5]) for l in shrank) if shrank else "-",
                                       max((int(l[5]) for l in shrank), default=0),
                                       sum(l[5] == "-" for l in failed), sum(l[5] == "" for l in failed)))
        if shrank:
            worst = max(shrank, key=lambda l: float(l[4]))
            print("  longest of those in the mutant's run: %s s (%s %s %s, %s steps)"
                  % (worst[4], worst[0], worst[1], worst[2], worst[5]))
    ran = [l for l in lines if l[6]]
    pairs = {}
    for l in ran:
        pairs[(l[3], l[6])] = pairs.get((l[3], l[6]), 0) + 1
    print("ran alone: %d" % len(ran))
    for (before, after), n in sorted(pairs.items()):
        group = [l for l in ran if l[3] == before and l[6] == after]
        worst = max(group, key=lambda l: float(l[7] or 0))
        unbounded = sum(l[11] == "run-wall" for l in group)
        print("  %s in the mutant's run, %s alone: %d; longest alone %s s (%s %s %s)%s"
              % (before, after, n, worst[7], worst[0], worst[1], worst[2],
                 ("; %d in their file's last run, bounded only by the alone run's wall" % unbounded)
                 if unbounded else ""))
    if ran:
        print("longest alone wall: %s s" % max(ran, key=lambda l: float(l[8] or 0))[8])


if __name__ == "__main__":
    main()
