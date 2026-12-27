#!/usr/bin/env python3
"""SW-28's open point: does the pinned SwiftLint have a SARIF reporter, and what does it carry that JSON does not?

usage: python3 -I Probes/SwiftLintReporters/probe.py [swiftlint] > Probes/SwiftLintReporters/results/<version>.txt

Lints a small tree made in a temporary directory and compares the two reporters. Runs only SwiftLint; no network.
"""
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

swiftlint = sys.argv[1] if len(sys.argv) > 1 else "swiftlint"
FILES = {
    ".swiftlint.yml": "included: [Sources]\nopt_in_rules: [force_unwrapping]\nfile_length: 12\n",
    "Sources/Cast.swift": 'let first = 1 as! Int\nlet second = first as? Int\nlet third = second!\n',
    "Sources/Long.swift": "".join(f"let value{n} = {n}\n" for n in range(15)),
    "Sources/Some dir/Accentué.swift": "let spaced = 1 as! Int   \n",
    "Sources/Late.swift": "\n\nlet late = 1\n",
    "Sources/Quiet.swift": "// swiftlint:disable:next force_cast\nlet quiet = 1 as! Int\n",
}


def lint(cwd, *arguments):
    done = subprocess.run([swiftlint, "lint", "--quiet", "--no-cache", *arguments], cwd=cwd, capture_output=True, text=True,
                          stdin=subprocess.DEVNULL, timeout=300, check=False)
    return done.returncode, done.stdout, done.stderr.strip()


def place(result):
    physical = result["locations"][0]["physicalLocation"]
    region = physical.get("region", {})
    return physical["artifactLocation"]["uri"], region.get("startLine"), region.get("startColumn")


print("SwiftLint", subprocess.run([swiftlint, "version"], capture_output=True, text=True, check=True).stdout.strip())
reporters = subprocess.run([swiftlint, "reporters"], capture_output=True, text=True, check=True).stdout
print("sarif reporter:", "yes" if re.search(r"^\| sarif ", reporters, re.M) else "no")
with tempfile.TemporaryDirectory(dir=os.path.expanduser("~")) as folder:   # not a temporary folder: see the /private case
    root = pathlib.Path(folder).resolve() / "package"
    for name, text in FILES.items():
        (root / name).parent.mkdir(parents=True, exist_ok=True)
        (root / name).write_text(text)
    code, text, _ = lint(root, "--reporter", "sarif")
    sarif = json.loads(text)
    run = sarif["runs"][0]
    code_json, text_json, _ = lint(root, "--reporter", "json")
    native = json.loads(text_json)
    print("exit status with an error-level violation: sarif", code, "json", code_json)
    print("sarif version:", sarif["version"], "| runs:", len(sarif["runs"]), "| run keys:", ", ".join(sorted(run)))
    print("results: sarif", len(run["results"]), "json", len(native))
    print("sarif result keys:", ", ".join(sorted({key for result in run["results"] for key in result})))
    print("sarif region keys:", ", ".join(sorted({key for result in run["results"]
                                                  for key in result["locations"][0]["physicalLocation"].get("region", {})})))
    print("json keys:", ", ".join(sorted({key for item in native for key in item})))
    left = [(*place(r), r["ruleId"], r["level"], r["message"]["text"]) for r in run["results"]]
    right = [(os.path.relpath(i["file"], root), i["line"], i["character"], i["rule_id"], i["severity"].lower(), i["reason"])
             for i in native]
    print("same violations in both, a missing column being SARIF's 1:",
          sorted(left) == sorted((*i[:2], i[2] or 1, *i[3:]) for i in right))
    print("a rule with no column:", next((l, r) for l, r in zip(sorted(left), sorted(right, key=str))
                                         if l[3] == "leading_whitespace")[0][1:4],
          "in sarif,", next((i[1], i[2], i[3]) for i in right if i[3] == "leading_whitespace"), "in json")
    print("partialFingerprints:", any("partialFingerprints" in r for r in run["results"]),
          "| baselineState:", any("baselineState" in r for r in run["results"]))
    print("a violation in a folder with a space:", next(p for p, *_ in left if "Some dir" in p))
    print("a whole-file rule's place:", next(place(r) for r in run["results"] if r["ruleId"] == "file_length"))
    print("rule descriptions in the sarif log:", len(run["tool"]["driver"]["rules"]))
    for reporter in ("sarif", "json"):
        outputs = {lint(root, "--reporter", reporter)[1] for _ in range(40)}
        items = [json.loads(o) for o in outputs]
        items = [i["runs"][0]["results"] if reporter == "sarif" else i for i in items]
        same = len({json.dumps(sorted(json.dumps(x, sort_keys=True) for x in i)) for i in items}) == 1
        print(f"40 runs of {reporter} over the same files: byte-identical {len(outputs) == 1}, the same once sorted {same}")
    outside = root.parent / "elsewhere"
    outside.mkdir()
    (outside / "base.yml").write_text(FILES[".swiftlint.yml"])
    hide = lambda value: str(value).replace(str(root.parent).lstrip("/"), "<dir>")
    text = lint(root.parent, "--reporter", "sarif", "--config", str(root / ".swiftlint.yml"), str(root / "Sources/Cast.swift"))[1]
    print("uri when run from the parent folder:", hide(place(json.loads(text)["runs"][0]["results"][0])[0]))
    code, text, error = lint(root, "--reporter", "sarif", "--config", str(outside / "base.yml"))
    print("config outside the tree, `included: [Sources]`: exit", code, "| output bytes", len(text), "|", hide(error).replace("/<dir>", "<dir>"))
    other = root.parent / "base"
    (other / "Sources").mkdir(parents=True)
    (other / ".swiftlint.yml").write_text(FILES[".swiftlint.yml"])
    (other / "Sources/Clean.swift").write_text("let good = 1\n")
    code, text, _ = lint(root, "--reporter", "json", "--config", str(other / ".swiftlint.yml"))
    print("config of another tree that has its own Sources: exit", code, "| results", len(json.loads(text)))
    nested = root / "Sources/.swiftlint.yml"
    nested.write_text("disabled_rules: [force_cast]\n")
    for label, extra in (("", ()), (", root config named by --config", ("--config", ".swiftlint.yml"))):
        found = json.loads(lint(root, "--reporter", "json", *extra)[1])
        print(f"a nested config disables force_cast{label}:", sum(i["rule_id"] == "force_cast" for i in found), "force_cast")
    nested.unlink()
    with tempfile.TemporaryDirectory(dir="/tmp") as linked:
        (pathlib.Path(linked) / "A.swift").write_text("let a = 1 as! Int\n")
        uri = place(json.loads(lint(linked, "--reporter", "sarif")[1])["runs"][0]["results"][0])[0]
        path = json.loads(lint(linked, "--reporter", "json")[1])[0]["file"]
        print("run from /tmp: sarif", uri.replace(linked[1:], "tmp/<dir>"), "| json", path.replace(linked, "/tmp/<dir>"))
        real = os.path.realpath(linked)
        uri = place(json.loads(lint(real, "--reporter", "sarif")[1])["runs"][0]["results"][0])[0]
        path = json.loads(lint(real, "--reporter", "json")[1])[0]["file"]
        print("run from its resolved path in /private: sarif", uri.replace(linked[1:], "tmp/<dir>"),
              "| json", path.replace(linked, "/tmp/<dir>"))
    link = root.parent / "link"
    link.symlink_to(root)
    uri = place(json.loads(lint(link, "--reporter", "sarif")[1])["runs"][0]["results"][0])[0]
    print("run through an ordinary link: sarif uri is relative:", uri.startswith("Sources/"))
    for name in FILES:
        if name.endswith(".swift"):
            (root / name).write_text("let good = 1\n")
    code, text, _ = lint(root, "--reporter", "sarif")
    print("no violations: exit", code, "| results", len(json.loads(text)["runs"][0]["results"]))
