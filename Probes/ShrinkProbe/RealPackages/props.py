"""The property tests of a SwiftPM package, read from its test sources (#18, SW-20).

python3 -I props.py PACKAGE_DIR          # one line per property test: name<TAB>file<TAB>line
python3 -I props.py PACKAGE_DIR --regex  # one Swift Testing --filter regex matching all of them
python3 -I props.py PACKAGE_DIR --imports  # the modules the property-test files import, one per line

A property test is a Swift Testing `@Test` function whose span (from its `@Test` to the next `@Test`
or the end of the file) contains `propertyCheck`. Test files are the `.swift` files under a directory
named `Tests` or `tests` (at any depth below PACKAGE_DIR, outside `.build`). Names are function base
names, so two suites' functions with one name share a regex entry; the regex is `[./](a|b|...)\\(`,
which `swift test --filter` matches against `Module.Suite/name(...)` and `Module/name(...)`.
"""

import os
import re
import sys

TEST_ATTR = re.compile(r"^\s*@Test\b")
FUNC = re.compile(r"\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)\s*[(<]")
IMPORT = re.compile(r"^\s*(?:@testable\s+)?import\s+(?:struct\s+|class\s+|enum\s+|func\s+)?([A-Za-z_][A-Za-z0-9_]*)")


def test_files(root):
    for directory, subdirs, files in os.walk(root):
        subdirs[:] = sorted(d for d in subdirs if d not in (".build", ".git", ".swiftpm"))
        parts = os.path.relpath(directory, root).split(os.sep)
        if not any(p in ("Tests", "tests") for p in parts):
            continue
        for name in sorted(files):
            if name.endswith(".swift"):
                yield os.path.join(directory, name)


def properties(root):
    found, imports = [], set()
    for path in test_files(root):
        with open(path, encoding="utf-8", errors="replace") as handle:
            lines = handle.read().split("\n")
        starts = [i for i, line in enumerate(lines) if TEST_ATTR.match(line)]
        has_property = False
        for k, start in enumerate(starts):
            end = starts[k + 1] if k + 1 < len(starts) else len(lines)
            span = lines[start:end]
            if not any("propertyCheck" in line for line in span):
                continue
            for offset, line in enumerate(span):
                match = FUNC.search(line)
                if match:
                    found.append((match.group(1), os.path.relpath(path, root), start + offset + 1))
                    has_property = True
                    break
        if has_property:
            for line in lines:
                match = IMPORT.match(line)
                if match:
                    imports.add(match.group(1))
    return found, imports


def main():
    root = sys.argv[1]
    found, imports = properties(root)
    if "--regex" in sys.argv:
        names = sorted({name for name, _, _ in found})
        print("[./](%s)\\(" % "|".join(names) if names else "")
    elif "--imports" in sys.argv:
        for name in sorted(imports):
            print(name)
    else:
        for name, path, line in found:
            print("%s\t%s\t%d" % (name, path, line))


if __name__ == "__main__":
    main()
