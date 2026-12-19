#!/usr/bin/env python3
"""Compares guest.sh's rounds on two platforms, PR by PR and row by row.

usage: compare.py <sample.tsv> <A round> <B round> [--a2 <A round>] [--b2 <B round>] [--names A,B]

Each round directory is guest.sh's out/<round>: log.tsv (a label's last line counts), <label>.json, <label>.pins-*.
Prints, as TSV: one line per PR of the sample (status, the four arms' statuses, rows, same cells, ran only on one
side, other differences, headline, time multiplier, seconds, whether both sides built with the same pins), a summary,
the first error of each arm that did not build, then every differing row. Rows are compared, and multipliers taken,
only where both production builds (R00 and R11) succeeded on both platforms: elsewhere every row differs for that one
reason. A test that ran on one side only is listed only when it failed there. With a second round of a platform, each
listed row says whether that platform's cells repeated (=) or changed (~) in it: the labels only, so a test can fail
differently under an `=`, and a row that differs only in the second round is not listed.
"""
import argparse
import json
import pathlib
import re
import statistics

ARMS = ("R00", "R01", "R10", "R11")
FAILED = ("FAIL", "CRASH", "ERROR", "TIMEOUT", "FLAKY", "UNATTRIBUTED")


def sample_labels(path):
    lines = path.read_text().splitlines()
    column = lines[0].split("\t").index("label")
    return [line.split("\t")[column] for line in lines[1:] if line]


def statuses(directory):
    """Each label's last log line: exit status (or prepare-failed) and seconds."""
    result = {}
    log = directory / "log.tsv"
    if log.exists():
        for line in log.read_text().splitlines():
            fields = line.split("\t")
            result[fields[0]] = (fields[1], fields[2])
    return result


def load(directory, label):
    path = directory / f"{label}.json"
    try:
        report = json.loads(path.read_text())
    except (OSError, ValueError):
        return None
    return report if isinstance(report, dict) and "rows" in report else None


def keyed(report):
    """The rows by ID and occurrence: the two branches of an `#if` can declare one ID twice (two rows, ID-3)."""
    result, seen = {}, {}
    for row in report["rows"]:
        text = json.dumps(row["id"], sort_keys=True)
        seen[text] = seen.get(text, 0) + 1
        result[text, seen[text]] = row
    return result


def cells(row):
    return tuple((row["cells"].get(arm) or {}).get("label", "-") for arm in ARMS)


def name(row):
    return "/".join(row["id"]["suite_path"] + [row["id"]["name"]])


def ran_only(left, right):
    """Whether a test that ran on the left read NOT-RUN on the right, in some arm."""
    return any(b == "NOT-RUN" and a != b for a, b in zip(left, right))


def failed(labels):
    return any(label.startswith(FAILED) for label in labels)


def arm_statuses(report):
    by_arm = {arm["arm"]: arm["status"] for arm in report["header"]["arms"]}
    return ",".join(by_arm.get(arm, "-") for arm in ARMS)


def build_failures(report):
    """Each production arm that did not build, with its first error: a missing module if there is one."""
    result = []
    for arm in report["header"]["arms"]:
        if arm["status"] != "build-failed":
            continue
        messages = [issue.get("message") or "" for issue in arm.get("build_diagnostics") or []]
        messages += re.findall(r"error: (.*)", arm.get("build_log") or "")
        messages = [m for m in messages if m and "nonzero exit code" not in m and m != "Build failed"
                    and not m.startswith("CompileC")]
        missing = [m for m in messages if m.startswith("no such module")]
        result.append((arm["arm"], arm.get("status_detail", ""), (missing or messages or ["?"])[0]))
    return result


def headline(report):
    values = report["headline"]
    text = "/".join(str(values.get(k, "-")) for k in ("changed", "discriminating", "held"))
    return text + (" head-broken" if values.get("head_broken") else "") + (" base-broken" if values.get("base_broken") else "")


def timing(report, field):
    value = (report.get("timing") or {}).get(field)
    return value if isinstance(value, (int, float)) else None


def pins(directory, label):
    result = {}
    for side in ("base", "head"):
        path = directory / f"{label}.pins-{side}"
        if path.exists():
            try:
                document = json.loads(path.read_text())
                result[side] = sorted((p.get("identity") or p.get("package"), (p.get("state") or {}).get("revision"))
                                      for p in document.get("pins") or (document.get("object") or {}).get("pins") or [])
            except ValueError:
                result[side] = "unreadable"
    return result


def pin_agreement(a, b):
    if not a and not b:
        return "none"
    if set(a) != set(b):
        return "one-side"
    return "same" if all(a[s] == b[s] for s in a) else "differ"


def compare(left, right):
    a, b = keyed(left), keyed(right)
    counts = {"same": 0, "a": 0, "b": 0, "other": 0, "rows-a-only": len(set(a) - set(b)), "rows-b-only": len(set(b) - set(a))}
    listed = []
    for k in sorted(set(a) & set(b)):
        x, y = cells(a[k]), cells(b[k])
        rules = a[k]["verdict"].get("primary"), b[k]["verdict"].get("primary")
        if x == y:
            counts["same"] += 1
        elif ran_only(x, y):
            counts["a"] += 1
        elif ran_only(y, x):
            counts["b"] += 1
        else:
            counts["other"] += 1
        one_sided = ran_only(x, y) or ran_only(y, x)
        if (one_sided and (failed(x) or failed(y))) or (not one_sided and (x != y or rules[0] != rules[1])):
            listed.append((k, name(a[k]), x, rules[0], y, rules[1]))
    return counts, listed


def repeat_mark(report, again, k):
    if report is None or again is None:
        return ""
    first, second = keyed(report).get(k), keyed(again).get(k)
    if first is None or second is None:
        return "?"
    return "=" if cells(first) == cells(second) else "~"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("sample", type=pathlib.Path)
    parser.add_argument("a", type=pathlib.Path)
    parser.add_argument("b", type=pathlib.Path)
    parser.add_argument("--a2", type=pathlib.Path)
    parser.add_argument("--b2", type=pathlib.Path)
    parser.add_argument("--names", default="A,B")
    options = parser.parse_args()
    an, bn = options.names.split(",")
    log_a, log_b = statuses(options.a), statuses(options.b)
    print("pr", f"{an} status", f"{bn} status", f"{an} arms", f"{bn} arms", "rows", "same cells", f"ran only on {an}",
          f"ran only on {bn}", "other", f"{an} headline", f"{bn} headline", f"{an} multiplier", f"{bn} multiplier",
          f"{an} seconds", f"{bn} seconds", "pins", sep="\t")
    total = {"same": 0, "a": 0, "b": 0, "other": 0, "rows-a-only": 0, "rows-b-only": 0}
    kinds, notes, multipliers, failures = {}, [], {an: [], bn: []}, []
    for label in sample_labels(options.sample):
        left, right = load(options.a, label), load(options.b, label)
        status = (log_a.get(label, ("missing", ""))[0], log_b.get(label, ("missing", ""))[0])
        agreement = pin_agreement(pins(options.a, label), pins(options.b, label))
        if left is None or right is None:
            kind = "no report on " + ("both" if left is None and right is None else an if left is None else bn)
            kinds[kind] = kinds.get(kind, 0) + 1
            print(label, *status, arm_statuses(left) if left else "-", arm_statuses(right) if right else "-",
                  *["-"] * 11, agreement, sep="\t")
            continue
        failed_a, failed_b = build_failures(left), build_failures(right)
        failures += [(label, side, *failure) for side, found in ((an, failed_a), (bn, failed_b)) for failure in found]
        if failed_a or failed_b:
            sides = [f"{side} ({'+'.join(f[0] for f in found)})" for side, found in ((an, failed_a), (bn, failed_b)) if found]
            kind = "did not build on " + " and ".join(sides)
            kinds[kind] = kinds.get(kind, 0) + 1
            print(label, *status, arm_statuses(left), arm_statuses(right), f"{len(left['rows'])}/{len(right['rows'])}",
                  *["-"] * 4, headline(left), headline(right), *["-"] * 4, agreement, sep="\t")
            continue
        counts, listed = compare(left, right)
        kind = "same cells" if counts["same"] == len(left["rows"]) == len(right["rows"]) else "differ"
        kinds[kind] = kinds.get(kind, 0) + 1
        for k, v in counts.items():
            total[k] += v
        both = (timing(left, "multiplier"), timing(right, "multiplier"))
        if None not in both:
            multipliers[an].append(both[0])
            multipliers[bn].append(both[1])
        seconds = [round(s) if s is not None else "-" for s in (timing(left, "total_seconds"), timing(right, "total_seconds"))]
        print(label, *status, arm_statuses(left), arm_statuses(right), f"{len(left['rows'])}/{len(right['rows'])}",
              counts["same"], counts["a"], counts["b"], counts["other"], headline(left), headline(right),
              *[m if m is not None else "-" for m in both], *seconds, agreement, sep="\t")
        again_a = load(options.a2, label) if options.a2 else None
        again_b = load(options.b2, label) if options.b2 else None
        for k, test, x, rule_x, y, rule_y in listed:
            notes.append((label, test, "|".join(x), rule_x, repeat_mark(left, again_a, k),
                          "|".join(y), rule_y, repeat_mark(right, again_b, k)))
    print()
    for kind, count in sorted(kinds.items()):
        print("prs", kind, count, sep="\t")
    rows = total["same"] + total["a"] + total["b"] + total["other"]
    print("rows compared", rows, sep="\t")
    for k in ("same", "a", "b", "other", "rows-a-only", "rows-b-only"):
        label = {"a": f"ran only on {an}", "b": f"ran only on {bn}"}.get(k, k)
        print("rows", label, total[k], f"{100 * total[k] / rows:.1f} %" if rows else "-", sep="\t")
    for side, values in multipliers.items():
        if values:
            # p90 by linear interpolation; a single value is its own p90.
            p90 = statistics.quantiles(values, n=10, method="inclusive")[8] if len(values) > 1 else values[0]
            print("multiplier", side, f"median {statistics.median(values):.2f}", f"p90 {p90:.2f}", f"max {max(values):.2f}",
                  f"n {len(values)}", sep="\t")
    print()
    print("pr", "platform", "arm", "detail", "first error", sep="\t")
    for failure in failures:
        print(*failure, sep="\t")
    print()
    print("pr", "test", f"{an} cells", f"{an} rule", f"{an} again", f"{bn} cells", f"{bn} rule", f"{bn} again", sep="\t")
    for note in notes:
        print(*[n if n is not None else "-" for n in note], sep="\t")


if __name__ == "__main__":
    main()
