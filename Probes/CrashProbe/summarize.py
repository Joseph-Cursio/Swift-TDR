"""Summaries for CrashProbe's run.sh (EX-9, SW-19).

  summarize.py case NAME MODE BACKTRACE CHANNEL STATUS START END DIR
      prints one case's summary: the console's crash lines, the event stream or xUnit file, and
      each new crash report (.ips) named in DIR/new-reports.txt. Nothing is copied from a report
      but its process names, delay, exception and frames; a last `summary:` line holds JSON.
  summarize.py table CAPTURES
      prints the table over every case's `summary:` line.
"""
import glob
import json
import os
import re
import sys

PRODUCTION = "Ledger"
TEST_FRAMES = ("CrashProbes", "XCTestCrashProbes")
MESSAGE = "negative amount"


def console_facts(text):
    lines = text.splitlines()
    fatal = [line for line in lines if "Fatal error:" in line]
    signal = [m.group(0) for m in re.finditer(r"(?i)exited with (unexpected )?signal code \d+", text)]
    frames = [re.sub(r"0x[0-9a-f]+", "0x…", line.strip()) for line in lines
              if re.search(r"\.swift:\d+", line) and (PRODUCTION in line or any(t in line for t in TEST_FRAMES))
              and "Fatal error:" not in line]
    privileged = [line for line in lines if "privileged" in line.lower()]
    return {
        "fatal_error_lines": fatal,
        "signal_lines": sorted(set(signal)),
        "backtrace_frames_with_file_line": frames,
        "privileged_executable_lines": len(privileged),
    }


def stream_facts(path):
    if not os.path.exists(path):
        return None
    kinds = {}
    ended = False
    issues = 0
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line:
            continue
        record = json.loads(line)
        payload = record.get("payload", {})
        kind = payload.get("kind", record.get("kind"))
        kinds[kind] = kinds.get(kind, 0) + 1
        if kind == "testEnded" and "traps()" in payload.get("testID", ""):
            ended = True
        if kind == "issueRecorded":
            issues += 1
    return {"kinds": dict(sorted(kinds.items())), "traps_testEnded": ended, "issueRecorded": issues}


def xunit_facts(path):
    if not os.path.exists(path):
        return None
    text = open(path, encoding="utf-8").read()
    return {
        "testcases": len(re.findall(r"<testcase ", text)),
        "failure_messages": re.findall(r'<failure message="([^"]*)"', text),
    }


def frame_text(images, frame):
    image = images[frame["imageIndex"]].get("name", "?") if "imageIndex" in frame else "?"
    symbol = frame.get("symbol")
    where = ""
    if frame.get("sourceFile"):
        where = " at %s:%s" % (os.path.basename(frame["sourceFile"]), frame.get("sourceLine", "?"))
    return "%s %s%s" % (image, symbol or "(no symbol)", where)


def report_facts(path, end):
    raw = open(path, encoding="utf-8", errors="replace").read()
    header, _, body = raw.partition("\n")
    body = json.loads(body)
    images = body.get("usedImages", [])
    threads = body.get("threads", [])
    triggered = next((t for t in threads if t.get("triggered")), threads[0] if threads else {})
    frames = triggered.get("frames", [])
    texts = [frame_text(images, f) for f in frames]
    production = [t for t in texts if PRODUCTION in t]
    tests = [t for t in texts if any(name in t for name in TEST_FRAMES)]
    exception = body.get("exception", {})
    return {
        "process": body.get("procName"),
        "parent": body.get("parentProc"),
        "responsible": body.get("responsibleProc"),
        "written_after_exit_s": round(os.path.getmtime(path) - end, 1),
        "exception": "%s/%s" % (exception.get("type"), exception.get("signal")),
        "frames": len(frames),
        "symbolicated_frames": sum(1 for f in frames if f.get("symbol")),
        "frames_with_file_line": sum(1 for f in frames if f.get("sourceFile")),
        "production_frames": production,
        "test_frames": tests,
        "first_frames": texts[:10],
        "names_test": "CRASH: fatalError" in raw or "XCTestCrashProbes/testTraps" in raw
        or "traps()/CrashProbes.swift" in raw,
        "has_fatal_error_message": MESSAGE in raw,
        "has_arguments": "--filter" in raw or "--event-stream" in raw or "--xunit" in raw,
    }


def case(argv):
    name, mode, backtrace, channel, status, start, end, directory = argv
    end = float(end)
    console = open(os.path.join(directory, "console.txt"), encoding="utf-8", errors="replace").read()
    reports = [line.strip() for line in open(os.path.join(directory, "new-reports.txt")) if line.strip()]
    summary = {
        "case": name,
        "channel": channel,
        "environment": mode,
        "SWIFT_BACKTRACE": backtrace,
        "exit": int(status),
        "console": console_facts(console),
        "stream": stream_facts(os.path.join(directory, "events.jsonl")),
        "xunit": xunit_facts(os.path.join(directory, "xunit.xml")),
        "crash_reports": [report_facts(path, end) for path in reports],
    }
    print("case %s: %s, %s environment, SWIFT_BACKTRACE %s, swift test exit %s"
          % (name, channel, mode, backtrace, status))
    facts = summary["console"]
    print("console: %d fatalError line(s): %s" % (len(facts["fatal_error_lines"]), facts["fatal_error_lines"]))
    print("console: signal lines: %s" % facts["signal_lines"])
    print("console: %d backtrace frame line(s) naming production or test code with file:line"
          % len(facts["backtrace_frames_with_file_line"]))
    for line in facts["backtrace_frames_with_file_line"]:
        print("  " + line)
    print("console: %d line(s) about privileged executables" % facts["privileged_executable_lines"])
    if summary["stream"] is not None:
        print("event stream: %s" % json.dumps(summary["stream"], sort_keys=True))
    if summary["xunit"] is not None:
        print("xunit: %s" % json.dumps(summary["xunit"], sort_keys=True))
    print("crash reports in DiagnosticReports: %d" % len(summary["crash_reports"]))
    for index, report in enumerate(summary["crash_reports"], 1):
        print("  report %d: process %s (parent %s, responsible %s), %s, written %+.1f s after swift test exited"
              % (index, report["process"], report["parent"], report["responsible"], report["exception"],
                 report["written_after_exit_s"]))
        print("    triggered thread: %d frames, %d with a symbol, %d with file:line"
              % (report["frames"], report["symbolicated_frames"], report["frames_with_file_line"]))
        print("    production frames: %s" % report["production_frames"])
        print("    test frames: %s" % report["test_frames"])
        print("    names the test (display name or runner ID; frames aside): %s; has the fatalError message: %s; has swift test's arguments: %s"
              % (report["names_test"], report["has_fatal_error_message"], report["has_arguments"]))
        print("    first frames:")
        for line in report["first_frames"]:
            print("      " + line)
    print("summary: " + json.dumps(summary, sort_keys=True))


def table(directory):
    rows = []
    for path in sorted(glob.glob(os.path.join(directory, "*.crash-reports.txt"))):
        for line in open(path, encoding="utf-8"):
            if line.startswith("summary: "):
                rows.append(json.loads(line[len("summary: "):]))
    order = {"swift-testing": 0, "xctest": 1}
    rows.sort(key=lambda r: (order.get(r["channel"], 9), r["environment"], r["SWIFT_BACKTRACE"]))
    print("| Case | Channel | Env | SWIFT_BACKTRACE | Exit | fatalError line | Console frames with file:line "
          "(production, test) | Stream testEnded / xUnit failure | .ips | .ips delay (s) | .ips production frames "
          "with file:line | .ips test frame with file:line |")
    print("|" + "---|" * 12)
    for r in rows:
        frames = r["console"]["backtrace_frames_with_file_line"]
        production = sum(1 for f in frames if PRODUCTION in f)
        test = sum(1 for f in frames if any(t in f for t in TEST_FRAMES))
        if r["stream"] is not None:
            channel = "testEnded: %s" % ("yes" if r["stream"]["traps_testEnded"] else "no")
        elif r["xunit"] is not None:
            channel = "failure: %s" % ",".join(r["xunit"]["failure_messages"]) or "none"
        else:
            channel = "no file"
        reports = r["crash_reports"]
        delay = ", ".join("%+.1f" % c["written_after_exit_s"] for c in reports) or "-"
        prod = ", ".join(str(sum(1 for f in c["production_frames"] if " at " in f)) for c in reports) or "-"
        tst = ", ".join(str(sum(1 for f in c["test_frames"] if " at " in f)) for c in reports) or "-"
        print("| %s | %s | %s | %s | %d | %s | %d, %d | %s | %d | %s | %s | %s |" % (
            r["case"], r["channel"], r["environment"], r["SWIFT_BACKTRACE"], r["exit"],
            "yes" if r["console"]["fatal_error_lines"] else "no", production, test, channel,
            len(reports), delay, prod, tst))


if __name__ == "__main__":
    if sys.argv[1] == "case":
        case(sys.argv[2:])
    else:
        table(sys.argv[2])
