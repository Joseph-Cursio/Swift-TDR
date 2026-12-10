"""The per-package table in ../results/crash-rerun.md ("Eleven tuning-1 packages") from crash-vm.sh's out directory.

python3 -I vm-table.py OUT

OUT holds LABEL.1.json, runs.tsv and streams.tsv. Per variant: the planted segment's tests and how many were
running and not started when the process died (streams.tsv, R11's full run), R11's rerun processes and seconds
(E94's block) with the count E101's rule gives for a crashed group of at most 8 (the running tests alone, one
together run when the pool is not empty, one for the selection's crash when R11 ran R01's selection; "halved"
above 8), R01's reruns, reruns ÷ head build+test, the whole run, its difference from the package's control and
E94's multiplier. Then per variant the medians and ranges across packages.
"""

import json, os, sys, statistics
out = sys.argv[1]
streams = {}
for line in open(os.path.join(out, "streams.tsv")):
    label, rest = line.rstrip("\n").split("\t")
    streams[label] = dict(kv.split("=", 1) for kv in rest.split())
walls = {l.split("\t")[0]: float(l.split("\t")[3]) for l in open(os.path.join(out, "runs.tsv"))}
order = [l.split("\t")[0] for l in open(os.path.join(out, "runs.tsv"))]
def doc(label):
    return json.load(open(os.path.join(out, label + ".1.json")))
rows = []
for label in order:
    slug, variant = label.rsplit("-", 1)
    d = doc(label); t = d["timing"]; arms = {a["arm"]: a for a in t["arms"]}
    st = streams[label]
    r11 = arms["R11"]; r01 = arms.get("R01")
    sel = sum(e["seconds"] for e in r11["selection_tests"]) > 0
    running, ns = int(st["running"]), int(st["not_started"])
    pred = None
    if variant != "pass" and running <= 8:
        pool = ns > 0 or running > 1
        pred = running + (1 if pool else 0) + (1 if sel else 0)
    rows.append(dict(slug=slug, variant=variant, listed=int(st["listed"]), running=running, ns=ns,
        n=r11["reruns"]["times"], s=r11["reruns"]["seconds"], pred=pred,
        r01n=r01["reruns"]["times"] if r01 else 0, r01s=r01["reruns"]["seconds"] if r01 else 0,
        hbt=t["head_build_test_seconds"], total=t["total_seconds"], mult=t["multiplier"], wall=walls[label],
        own=sum(e["seconds"] for e in r11["tests"])))
ctl = {r["slug"]: r for r in rows if r["variant"] == "pass"}
print("| Package | Variant | Tests in segment | Running / not started at the crash | R11 rerun processes (rule) | R11 reruns (s) | s per process | R01 reruns (n, s) | Reruns ÷ head B+T | Whole run (s) | − control (s) | Multiplier |")
print("|" + "---|" * 12)
for r in rows:
    c = ctl[r["slug"]]
    if r["variant"] == "pass":
        print("| %s | control | %d | – | 0 | 0 | – | 0 | – | %.1f | – | %.2f |" % (r["slug"], r["listed"], r["total"], r["mult"]))
        continue
    print("| %s | %s | %d | %d / %d | %d (%s) | %.1f | %.2f | %d, %.1f | %.2f | %.1f | +%.1f | %.2f |" % (
        r["slug"], r["variant"], r["listed"], r["running"], r["ns"], r["n"], r["pred"] if r["pred"] is not None else "halved",
        r["s"], r["s"] / r["n"], r["r01n"], r["r01s"], r["s"] / r["hbt"], r["total"], r["total"] - c["total"], r["mult"]))
def med(xs): return statistics.median(xs)
print()
for v in ("free", "mid", "late", "pass"):
    rs = [r for r in rows if r["variant"] == v]
    if v == "pass":
        print("pass n=%d total med %.1f range %.1f-%.1f mult med %.2f range %.2f-%.2f own %.2f-%.2f" % (len(rs), med([r["total"] for r in rs]), min(r["total"] for r in rs), max(r["total"] for r in rs), med([r["mult"] for r in rs]), min(r["mult"] for r in rs), max(r["mult"] for r in rs), min(r["own"] for r in rs), max(r["own"] for r in rs)))
        continue
    per = [r["s"] / r["n"] for r in rs]
    print("%s n=%d procs med %s range %d-%d; s med %.1f range %.1f-%.1f; s/proc med %.2f range %.2f-%.2f; ÷hbt med %.2f range %.2f-%.2f; delta med %.1f range %.1f-%.1f; mult med %.2f range %.2f-%.2f; share med %.2f; pred mismatches %s" % (
        v, len(rs), med([r["n"] for r in rs]), min(r["n"] for r in rs), max(r["n"] for r in rs),
        med([r["s"] for r in rs]), min(r["s"] for r in rs), max(r["s"] for r in rs),
        med(per), min(per), max(per),
        med([r["s"]/r["hbt"] for r in rs]), min(r["s"]/r["hbt"] for r in rs), max(r["s"]/r["hbt"] for r in rs),
        med([r["total"]-ctl[r["slug"]]["total"] for r in rs]), min(r["total"]-ctl[r["slug"]]["total"] for r in rs), max(r["total"]-ctl[r["slug"]]["total"] for r in rs),
        med([r["mult"] for r in rs]), min(r["mult"] for r in rs), max(r["mult"] for r in rs),
        med([r["s"]/r["total"] for r in rs]),
        [r["slug"] for r in rs if r["pred"] is not None and r["pred"] != r["n"]]))
allper = [r["s"]/r["n"] for r in rows if r["n"]] + [r["r01s"]/r["r01n"] for r in rows if r["r01n"]]
print("all per-process (R11+R01) med %.2f range %.2f-%.2f n=%d" % (med(allper), min(allper), max(allper), len(allper)))
r01 = [r["r01s"] for r in rows if r["r01n"]]
print("R01 reruns range %.1f-%.1f n=%d" % (min(r01), max(r01), len(r01)))
