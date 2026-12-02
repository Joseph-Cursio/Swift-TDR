"""Write the `swift test --filter` alternations for one hybrid arm's selection (EX-2), read from a
revid PR report (schema 1.2/1.3): header.arms[arm].selection.keys, with each key's framework taken
from the rows. Patterns follow SwiftTestFilter: XCTest `^Module\\.Class/name$`, Swift Testing the key
prefix `^Module\\.Suite/name` (no runner ID in the report).

usage: python3 -I selection_filters.py REPORT ARM OUTDIR  -> OUTDIR/st.txt, OUTDIR/xc.txt (one
pattern per file, possibly empty), and prints "<swift-testing count> <xctest count>".
"""
import json
import os
import re
import sys


def key_tuple(key):
    return (key["module"], tuple(key["suite_path"]), key["name"])


def main():
    report, arm, outdir = sys.argv[1:4]
    with open(report) as handle:
        document = json.load(handle)
    header = next(a for a in document["header"]["arms"] if a["arm"] == arm)
    keys = [key_tuple(k) for k in (header.get("selection") or {}).get("keys", [])]
    side = "head_id" if arm == "R01" else "base_id"
    frameworks = {}
    for row in document["rows"]:
        for field in (side, "head_id", "base_id"):
            if row.get(field):
                frameworks.setdefault(key_tuple(row[field]), row["framework"])
    st, xc = [], []
    for module, suite, name in sorted(set(keys)):
        if frameworks.get((module, suite, name)) == "xctest":
            xc.append("^" + r"\.".join(re.escape(p) for p in (module,) + suite) + "/" + re.escape(name) + "$")
        else:
            st.append("^" + re.escape(module) + r"\." + "/".join(re.escape(p) for p in suite + (name,)))
    os.makedirs(outdir, exist_ok=True)
    with open(os.path.join(outdir, "st.txt"), "w") as handle:
        handle.write("|".join(st))
    with open(os.path.join(outdir, "xc.txt"), "w") as handle:
        handle.write("|".join(xc))
    print(len(st), len(xc))


main()
