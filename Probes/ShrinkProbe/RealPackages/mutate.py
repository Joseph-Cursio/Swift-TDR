"""Single-line mutants of a package's production code, for #18 (SW-20): red property tests on real code.

python3 -I mutate.py sites PACKAGE_DIR            # rank<TAB>file<TAB>line<TAB>operator, best rank first
python3 -I mutate.py apply PACKAGE_DIR FILE LINE OPERATOR   # rewrites that line in place, prints both

Production files are the `.swift` files under `Sources/<Module>/` for each module the package's
property-test files import (props.py --imports); when none of those directories exists, every `.swift`
file under `Sources/` (or `sources/`). Generated files (`.pb.swift`, a `Generated`
directory) are left out. A site is a line holding one of OPERATORS (first occurrence on
the line, outside a string literal by a quote count), on a line that is not a comment, an import, an
attribute or a compiler directive. Sites are ranked by SHA-256 of `file:line:operator`, so the order
is fixed and spread over the files, with no system RNG. Many mutants do not compile (`<` in a generic,
say); the driver reverts those.
"""

import hashlib
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import props  # noqa: E402

OPERATORS = [
    ("lt", " < ", " <= "), ("le", " <= ", " < "), ("gt", " > ", " >= "), ("ge", " >= ", " > "),
    ("eq", " == ", " != "), ("ne", " != ", " == "), ("and", " && ", " || "), ("or", " || ", " && "),
    ("plus1", " + 1", " - 1"), ("minus1", " - 1", " + 1"), ("addeq", " += ", " -= "), ("subeq", " -= ", " += "),
    ("true", "true", "false"), ("false", "false", "true"), ("min", ".min(", ".max("), ("max", ".max(", ".min("),
]
WORD = {"true", "false"}
SKIP = ("//", "/*", "*", "import ", "@", "#")


def production_files(root):
    imports = props.properties(root)[1]
    # Exact names from the directory listing: on a case-insensitive disk `Sources` and `sources` are one.
    bases = [os.path.join(root, d) for d in sorted(os.listdir(root)) if d in ("Sources", "sources")
             and os.path.isdir(os.path.join(root, d))]
    chosen = [os.path.join(b, m) for b in bases for m in sorted(imports) if os.path.isdir(os.path.join(b, m))]
    for top in chosen or bases:
        for directory, subdirs, files in os.walk(top):
            subdirs.sort()
            for name in sorted(files):
                path = os.path.relpath(os.path.join(directory, name), root)
                if name.endswith(".swift") and not name.endswith(".pb.swift") and "Generated" not in path.split(os.sep):
                    yield path


def find(line, key):
    for name, old, _ in OPERATORS:
        if name != key:
            continue
        if old in WORD:
            match = re.search(r"\b%s\b" % old, line)
            return match.start() if match else -1
        return line.find(old)
    raise SystemExit("unknown operator %s" % key)


def sites(root):
    out = []
    for path in production_files(root):
        with open(os.path.join(root, path), encoding="utf-8", errors="replace") as handle:
            lines = handle.read().split("\n")
        for number, line in enumerate(lines, 1):
            stripped = line.strip()
            if not stripped or stripped.startswith(SKIP):
                continue
            for name, _, _ in OPERATORS:
                at = find(line, name)
                if at < 0 or line[:at].count('"') % 2:
                    continue
                key = "%s:%d:%s" % (path, number, name)
                out.append((hashlib.sha256(key.encode()).hexdigest(), path, number, name))
    out.sort()
    return out


def apply(root, path, number, key):
    full = os.path.join(root, path)
    with open(full, encoding="utf-8", errors="replace") as handle:
        lines = handle.read().split("\n")
    line = lines[number - 1]
    at = find(line, key)
    if at < 0:
        raise SystemExit("operator %s not on %s:%d" % (key, path, number))
    old, new = next((o, n) for k, o, n in OPERATORS if k == key)
    lines[number - 1] = line[:at] + new + line[at + len(old):]
    with open(full, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines))
    print("- " + line.strip())
    print("+ " + lines[number - 1].strip())


def main():
    if sys.argv[1] == "sites":
        for rank, path, number, name in sites(sys.argv[2]):
            print("%s\t%s\t%d\t%s" % (rank[:12], path, number, name))
    elif sys.argv[1] == "apply":
        apply(sys.argv[2], sys.argv[3], int(sys.argv[4]), sys.argv[5])
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
