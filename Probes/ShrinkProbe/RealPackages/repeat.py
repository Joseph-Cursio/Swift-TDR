"""pbt-repeat-vm.sh's runs, one line each, from their streams (#18, SW-20).

python3 -I repeat.py OUT_DIR FIRST_OUT [CONSOLE]

OUT_DIR is pbt-repeat-vm.sh's out/: <slug>/<mutant>.<on|off>.<name>.<n>.jsonl. The file names carry the
mutant, the mode, the name and the repeat, so runs.tsv is not needed (the first run's runs.tsv kept only
its last mutant per package). FIRST_OUT is pbt-vm.sh's out/, whose <slug>/props.tsv names the property
tests: the `--filter` also selects same-named tests in other suites, so a run's tests are those whose name
and file match a property test. CONSOLE, the vm.sh console, adds each run's wall seconds and whether the cap
stopped it. Per run: those tests, their statuses, the longest one's seconds (reds.stream: a test cut short
by its process is bounded by the next target's start) and the shrink steps (a number, `-` for an unshrunk
input, blank for no failure). The sentinel's line says whether that mode's build shrinks.
"""

import collections
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reds  # noqa: E402

RUN = re.compile(r"^(?P<mutant>m\d+)\.(?P<mode>on|off)\.(?P<name>[^.]+)\.(?P<n>\d+)\.jsonl$")
SENTINEL = re.compile(r"^(?P<mutant>m\d+)\.(?P<mode>on|off)\.sentinel\.jsonl$")
CONSOLE_PACKAGE = re.compile(r"^== (\S+) (m\d+) ")
CONSOLE_RUN = re.compile(r"^\s+(on|off) (\S+) #(\d+): rc (\d+), ([\d.]+) s, stopped (\d)")


def walls(console):
    """(slug, mutant, mode, name, n) -> (wall seconds, stopped) from the vm.sh console."""
    found, slug, mutant = {}, None, None
    for line in open(console, encoding="utf-8", errors="replace") if console else []:
        package = CONSOLE_PACKAGE.match(line)
        if package:
            slug, mutant = package.group(1).replace("/", "-"), package.group(2)
            continue
        run = CONSOLE_RUN.match(line)
        if run and slug:
            mode, name, n, _, wall, stopped = run.groups()
            found[(slug, mutant, mode, name, int(n))] = (float(wall), stopped == "1")
    return found


def main():
    out, first = sys.argv[1], sys.argv[2]
    timing = walls(sys.argv[3] if len(sys.argv) > 3 else None)
    print("# slug\tmutant\tmode\tname\trepeat\ttests\tstatuses\tlongest_s\tsteps\twall_s\tstopped")
    summary = collections.defaultdict(list)
    for slug in sorted(os.listdir(out)):
        directory = os.path.join(out, slug)
        if not os.path.isdir(directory):
            continue
        props = {(row[0], os.path.basename(row[1])) for row in reds.tsv(os.path.join(first, slug, "props.tsv"))
                 if len(row) > 1}
        props.add(("zzShrinkSentinel", "ZZShrinkSentinel.swift"))
        for file in sorted(os.listdir(directory)):
            run, sentinel = RUN.match(file), SENTINEL.match(file)
            if not run and not sentinel:
                continue
            match = run or sentinel
            name = run.group("name") if run else "zzShrinkSentinel"
            n = int(run.group("n")) if run else 1
            tests = [v for v in reds.stream(os.path.join(directory, file)).values()
                     if v[0] == name and (v[0], v[1]) in props]
            statuses = collections.Counter(v[2] for v in tests)
            longest = max((v[3] or 0.0 for v in tests), default=0.0)
            steps = ",".join(sorted({str(v[4]) for v in tests if v[4] != ""})) or ""
            wall, stopped = timing.get((slug, match.group("mutant"), match.group("mode"), name, n), (None, None))
            print("\t".join([slug, match.group("mutant"), match.group("mode"), name, str(n), str(len(tests)),
                             ", ".join("%s %d" % kv for kv in sorted(statuses.items())), "%.3f" % longest, steps,
                             "" if wall is None else "%.1f" % wall, "" if stopped is None else str(int(stopped))]))
            summary[(slug, match.group("mutant"), match.group("mode"), name)].append(
                (statuses, longest, steps, wall, stopped))
    for (slug, mutant, mode, name), runs in sorted(summary.items()):
        statuses = collections.Counter()
        for run in runs:
            statuses.update(run[0])
        print("%s %s %s %s: %d runs; %s; longest %.3f s; wall max %s; stopped %d; steps %s" % (
            slug, mutant, mode, name, len(runs), ", ".join("%s %d" % kv for kv in sorted(statuses.items())),
            max(r[1] for r in runs), max((r[3] for r in runs if r[3] is not None), default="-"),
            sum(1 for r in runs if r[4]), " ".join(r[2] or "." for r in runs)))


if __name__ == "__main__":
    main()
