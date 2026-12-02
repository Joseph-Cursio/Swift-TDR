"""The table over EnvProbe's scrubbed reports (§12.6, EX-10, EX-11).

  summarize.py CAPTURES
      reads every CAPTURES/<case>.<framework>[.<n>].json and prints one row per distinct
      observation, with how many processes reported it.
"""
import glob
import json
import os
import re
import sys


def general(path):
    """One spelling for every revid arm's per-invocation home."""
    return re.sub(r"revid-arms/[^/]+/(R\d\d)/runs/\d+/", r"revid-arms/<run>/<arm>/runs/<n>/", path)


def row(report):
    locale = report["locale"]
    home = report["home"]
    temporary = report["temporary"]
    defaults = report["userDefaults"]
    legacy = report["legacyKeychain"]
    file_based = report["secItem"]["fileBasedKeychain"]
    protected = report["secItem"]["dataProtectionKeychain"]
    secitem = "add %s, find %s, delete %s, verify %s; in %s" % (
        file_based["addStatus"], file_based.get("findStatus", "-"), file_based["deleteStatus"],
        file_based["verifyStatus"], file_based.get("keychainPath", "-"))
    return [
        report["framework"],
        "%s (argument domain %s)" % (locale["current"], locale["appleLocaleInArgumentDomain"]),
        "%s / %s" % (locale["formattedNumber"], locale["formattedDate"]),
        "%s %s" % (report["timeZone"]["current"], report["timeZone"]["abbreviation"]),
        "%s (follows HOME: %s)" % (general(home["NSHomeDirectory"]), home["NSHomeDirectoryFollowsHOME"]),
        "%s (follows TMPDIR: %s)" % (temporary["NSTemporaryDirectory"], temporary["NSTemporaryDirectoryFollowsTMPDIR"]),
        "%s (left: %s)" % (", ".join(defaults["plistLandedIn"]), defaults["plistsLeftAfterCleanup"]),
        "%s %s" % (legacy["copyDefaultStatus"], legacy.get("defaultPath") or ""),
        secitem,
        "add %s, gone %s" % (protected["addStatus"], protected["itemGoneAfterwards"]),
    ]


def main(directory):
    header = ["Case", "Framework", "Locale.current", "1234.5 / 2025-03-14T12:00Z", "TimeZone.current",
              "NSHomeDirectory()", "NSTemporaryDirectory()", "UserDefaults(suiteName:) plist",
              "SecKeychainCopyDefault", "SecItem, file-based keychain", "SecItem, data protection", "Processes"]
    rows = {}
    for path in sorted(glob.glob(os.path.join(directory, "*.json"))):
        name = os.path.basename(path)
        case = name.split(".")[0]
        report = json.load(open(path, encoding="utf-8"))
        if "framework" not in report:
            continue
        key = tuple([case] + row(report))
        rows[key] = rows.get(key, 0) + 1
    print("| " + " | ".join(header) + " |")
    print("|" + "---|" * len(header))
    for key in rows:
        print("| " + " | ".join(str(cell) for cell in key) + " | %d |" % rows[key])


if __name__ == "__main__":
    main(sys.argv[1])
