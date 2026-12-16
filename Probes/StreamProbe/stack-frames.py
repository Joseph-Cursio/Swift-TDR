"""WL-1's stack_frames evidence from one capture directory (run.sh and run-linux.sh write it to stack-frames.txt)."""
import json, os, sys
out = sys.argv[1]
print("failsInHelper() (the call is OutcomeProbes.swift:140's body, the #expect is in the helper at line 134)")
for name in ["stream-0", "helper-1", "helper-6.2", "stream-6.3", "stream-6.4", "helper-99"]:
    for line in open(os.path.join(out, name + ".jsonl"), encoding="utf-8"):
        record = json.loads(line)
        payload = record.get("payload", {})
        if payload.get("kind") == "issueRecorded" and "failsInHelper" in payload.get("testID", ""):
            issue = payload["issue"]
            backtrace = issue.get("_backtrace")
            frames = len(backtrace) if isinstance(backtrace, list) else 0
            sample = backtrace[0] if frames else None
            print("%-11s record version %-6s issue keys %s; sourceLocation line %s; _backtrace: %s"
                  % (name, json.dumps(record.get("version")), sorted(issue), issue["sourceLocation"]["line"],
                     "%d frames, first %s" % (frames, json.dumps(sample, sort_keys=True)) if frames else "absent"))
            break
# WL-1 reads [stack] only for ERROR and CRASH cells, so the thrown-error issues are the evidence.
print()
print("Errors: throwsError() throws out of the test (an ERROR cell), recordsError() passes an error to Issue.record (FAIL)")
for name in ["stream-0", "stream-6.3", "stream-6.4"]:
    issues = with_backtrace = 0
    for line in open(os.path.join(out, name + ".jsonl"), encoding="utf-8"):
        record = json.loads(line)
        payload = record.get("payload", {})
        if payload.get("kind") != "issueRecorded":
            continue
        issue = payload["issue"]
        issues += 1
        with_backtrace += any("backtrace" in key.lower() for key in issue)
        for test in ["throwsError()", "recordsError()"]:
            if "/" + test in payload.get("testID", ""):
                print("%-11s %-15s issue keys %s" % (name, test, sorted(issue)))
    print("%-11s %d issueRecorded events, %d with a backtrace key" % (name, issues, with_backtrace))
