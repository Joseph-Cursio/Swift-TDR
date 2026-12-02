"""Summarises a `revid pr --format json` report of the SW-20 run: per row its class, primary rule,
level and each arm's cell (label, outcome kind, repeats), plus the header's warnings and disclosures
that mention a timeout, a watchdog or a rerun, and the timing block's per-arm test, rerun and repeat
seconds. Usage: python3 -I summarize-revid.py REPORT.json META.txt
"""

import json
import sys


def main():
    report = json.load(open(sys.argv[1]))
    print(open(sys.argv[2]).read().rstrip())
    print(f"schema_version {report.get('schema_version')}")
    headline = report.get("headline")
    if headline:
        print("headline:", json.dumps(headline, sort_keys=True)[:600])
    for row in report["rows"]:
        ident = row["id"]
        name = "/".join([ident["module"], *ident.get("suite_path", []), ident["name"]])
        verdict = row.get("verdict", {})
        flags = row.get("facts", {}).get("flags", [])
        print(f"\nrow {name}: class {row['class']}, primary {verdict.get('primary')}, "
              f"level {verdict.get('level')}, repeated {row.get('repeated')}, flags {flags}")
        for arm, cell in sorted(row["cells"].items()):
            outcome = cell.get("outcome", {})
            extra = {k: v for k, v in outcome.items() if k != "kind"}
            issues = len(cell.get("issues", []))
            print(f"  {arm}: {cell.get('label')} ({outcome.get('kind')}) run {cell.get('run')} "
                  f"issues {issues} {json.dumps(extra, sort_keys=True) if extra else ''}".rstrip())
        for finding in verdict.get("findings", []):
            print(f"  finding {finding.get('rule')} {finding.get('level')}: {finding.get('title')}")
    header = report.get("header", {})
    print()
    for arm in header.get("arms", []):
        print(f"arm {arm['arm']}: status {arm.get('status')}, isolated reruns {arm.get('isolated_reruns')}, "
              f"warnings {arm.get('warnings')}")
    words = ("timeout", "watchdog", "rerun", "seed", "repeat")
    for key in ("disclosures", "warnings"):
        for line in header.get(key, []) or []:
            text = line if isinstance(line, str) else json.dumps(line, sort_keys=True)
            if any(word in text.lower() for word in words):
                print(f"header.{key}: {text}")
    for entry in header.get("config", {}).get("entries", []):
        if entry["key"] in ("watchdog", "repeat"):
            print(f"config {entry['key']}: {entry['values']} ({entry['source']})")
    timing = report.get("timing")
    if timing:
        print("\ntiming (s):")
        for arm in timing.get("arms", []):
            tests = sum(t["seconds"] for t in arm.get("tests", []))
            selection = sum(t["seconds"] for t in arm.get("selection_tests", []))
            print(f"  {arm['arm']}: total {arm['seconds']:.1f}, build {arm['build']['seconds']:.1f}, "
                  f"tests {tests:.1f}, selection tests {selection:.1f}, "
                  f"reruns {arm['reruns']['seconds']:.1f} x{arm['reruns']['times']}, "
                  f"repeats {arm['repeats']['seconds']:.1f} x{arm['repeats']['times']}")
        rest = {k: v for k, v in timing.items() if k != "arms"}
        print("  " + json.dumps(rest, sort_keys=True)[:800])


if __name__ == "__main__":
    main()
