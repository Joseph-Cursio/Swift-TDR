"""M0 figures for one corpus draw, from its committed records only (no network, no build).

python3 -I Probes/CorpusProfile/summarize.py [DRAW] [--corpus DIR] [--rules FILE]

Reads DIR/draws/DRAW/{draw,screen,build,build-timing}.json, DIR/frame.json and the rule table
(docs/rules.md) and prints Markdown: buildability by cause (§16 M0, §13.3), EX-10's cutoff outcomes,
the hybrid-gating share (SW-9, VA-1), the static class frequencies and each suspicious-or-above rule's
firing-rate upper bound (VA-3), VA-7's test-change share and VA-9 (a) and (d). Defaults: tuning-1,
docs/corpus, docs/rules.md, from the repository root.

Statistics: a share has two 95 % intervals. Wilson treats PRs as independent; the cluster interval
(ratio estimator, repositories as clusters, normal approximation, clipped to [0, 1]) allows for up to
k PRs per repository. Median as statistics.median, p90 by nearest rank, as docs/m0-measurements.md.
"""

import collections
import json
import math
import os
import statistics
import sys

Z = 1.959964
BUILT = ("builds", "builds-with-repair")
SM1_MIN_N = 20  # SM-1's illustrative minimum n
TEST_CHANGE = ("new", "modified", "dropped", "silenced")  # VA-7: strata that are a test change
MODIFIED = ("modified-structural", "modified-assertive", "modified-input", "expectation-rerecorded")
CAUSES = ("compiler-or-language", "dependency-resolution", "cutoff-failed", "platform", "other")
HEAD_BUILT = BUILT + ("base-broken",)
# Rules every alternative of which reads only arms on head production code: under B1 (EX-13, E100) they
# still evaluate on a PR whose base does not build, so their population includes base-broken PRs. M9, N4
# and N5 read R11 only; X5 reads R00 or R10, and B1 removes the R00 alternative, leaving R10.
HEAD_ONLY = {"M9", "N4", "N5", "X5"}


def load(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def repository(pr_id):
    return pr_id.split("#", 1)[0]


def wilson(x, n):
    if n == 0:
        return (0.0, 0.0)
    p = x / n
    centre = (p + Z * Z / (2 * n)) / (1 + Z * Z / n)
    half = Z * math.sqrt(p * (1 - p) / n + Z * Z / (4 * n * n)) / (1 + Z * Z / n)
    return (max(0.0, centre - half), min(1.0, centre + half))


def clustered(flags):
    """flags: [(repository, 0 or 1)]. The ratio estimator's 95 % interval with repositories as clusters."""
    groups = collections.defaultdict(lambda: [0, 0])
    for repo, flag in flags:
        groups[repo][0] += flag
        groups[repo][1] += 1
    clusters = len(groups)
    total = sum(m for _, m in groups.values())
    if clusters < 2 or total == 0:
        return (0.0, 1.0)
    p = sum(y for y, _ in groups.values()) / total
    variance = clusters / (clusters - 1) * sum((y - p * m) ** 2 for y, m in groups.values()) / total ** 2
    half = Z * math.sqrt(variance)
    return (max(0.0, p - half), min(1.0, p + half))


def pct(x):
    return f"{100 * x:.1f} %"


def share(flags):
    """'x / n (p %; Wilson a–b %, cluster c–d %)' for [(repository, flag)]."""
    n = len(flags)
    x = sum(flag for _, flag in flags)
    if n == 0:
        return "0 / 0"
    w = wilson(x, n)
    if x in (0, n):  # the cluster interval has no width when every repository agrees
        return f"{x} / {n} ({pct(x / n)}; Wilson {100 * w[0]:.1f}–{100 * w[1]:.1f} %)"
    c = clustered(flags)
    return (f"{x} / {n} ({pct(x / n)}; Wilson {100 * w[0]:.1f}–{100 * w[1]:.1f} %, "
            f"cluster {100 * c[0]:.1f}–{100 * c[1]:.1f} %)")


def bound_text(x, n):
    """'x / n (p %; Wilson upper u %)' and the N figures for SM-1's minimum."""
    w = wilson(x, n)
    point = math.ceil(SM1_MIN_N / (x / n)) if x else "∞"
    conservative = math.ceil(SM1_MIN_N / w[1]) if w[1] else "∞"
    return f"{x} / {n} ({pct(x / n)}; Wilson ≤ {100 * w[1]:.1f} %)", point, conservative


def nearest_rank(values, q):
    ordered = sorted(values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)]


def suspicious_rules(path):
    """(id, level, scope classes or None for run-level, scope text) for each suspicious-or-above rule."""
    rules = []
    in_rules = False
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            if line.startswith("## Rules"):
                in_rules = True
                continue
            if in_rules and line.startswith("## "):
                break
            if not in_rules or not line.startswith("| ") or line.startswith("| ID") or line.startswith("|---"):
                continue
            cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
            rule_id, level, scope = cells[0], cells[1], cells[2]
            if "suspicious" not in level:
                continue
            classes = None if scope.startswith("run:") else [c.strip() for c in scope.split(",")]
            rules.append((rule_id, level, classes, scope))
    return rules


def main(argv):
    draw_name = "tuning-1"
    corpus = "docs/corpus"
    rules_path = "docs/rules.md"
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == "--corpus":
            corpus = args.pop(0)
        elif arg == "--rules":
            rules_path = args.pop(0)
        else:
            draw_name = arg
    directory = os.path.join(corpus, "draws", draw_name)
    draw = load(os.path.join(directory, "draw.json"))
    screen = {p["id"]: p for p in load(os.path.join(directory, "screen.json"))["prs"]}
    build_doc = load(os.path.join(directory, "build.json"))
    build = {p["id"]: p for p in build_doc["prs"]}
    timing = load(os.path.join(directory, "build-timing.json"))
    frame = load(os.path.join(corpus, "frame.json"))
    ids = [p["id"] for p in draw["prs"]] if isinstance(draw["prs"], list) else sorted(screen)
    n = len(ids)
    built = [i for i in ids if build[i]["status"] in BUILT]
    out = []
    emit = out.append

    # The draw.
    repos_with_prs = sorted({repository(i) for i in ids})
    per_repo = collections.Counter(repository(i) for i in ids)
    emit(f"# {draw_name}: M0 figures\n")
    emit(f"Generated by `python3 -I Probes/CorpusProfile/summarize.py {draw_name}` from the committed records.\n")
    emit("## The draw\n")
    emit("| Item | Value |\n|---|---|")
    emit(f"| Split, seed | {draw['split']}, `{draw['seed']}` |")
    available = collections.Counter(min(r["prs_available"], 4) for r in draw["repos"])
    emit(f"| Repositories drawn (m), PRs per repository (k) | {draw['m']} of {draw['repos_in_split']} "
         f"in the split, k = {draw['k']} |")
    emit(f"| Drawn repositories by ordinary merged PRs available in the window | "
         f"{', '.join(f'{k if k < 4 else chr(8805) + str(4)}: {v}' for k, v in sorted(available.items()))} |")
    emit(f"| Repositories with ≥ 1 ordinary merged PR | {len(repos_with_prs)} |")
    emit(f"| PRs | {n} ({', '.join(f'{c} with {k}' for k, c in sorted(collections.Counter(per_repo.values()).items()))} "
         f"per repository) |")
    emit(f"| Merge methods | {', '.join(f'{k} {v}' for k, v in sorted(collections.Counter(screen[i]['merge_method'] for i in ids).items()))} |")
    emit(f"| Screen | {', '.join(f'{k} {v}' for k, v in sorted(collections.Counter(screen[i]['status'] for i in ids).items()))} |")
    emit(f"| Build | revid `{build_doc['revid_commit'][:7]}`, binary SHA-256 `{build_doc['revid_binary_sha256'][:12]}`, "
         f"{build_doc['toolchain_line']}; {timing['machine']['model']}, {timing['machine']['cpu_count']} CPUs, "
         f"macOS build {timing['machine']['os_build']} |")
    emit("")

    # Buildability (§16 M0, §13.3, §12.8).
    status = collections.Counter(build[i]["status"] for i in ids)
    emit("## Buildability (§16 M0, §13.3)\n")
    emit("Both sides build on Swift 6.4 (R00 and R11 at `--tier 0`, dependencies per EX-10's cutoff at the merge day).\n")
    emit("| Status | PRs |\n|---|---|")
    for key in ("builds", "builds-with-repair", "base-broken", "head-broken", "both-broken", "infra", "tool-error", "not-run"):
        emit(f"| {key} | {status.get(key, 0)} |")
    emit("")
    no_cutoff = [i for i in built
                 if any("not applied" in d or "could not be met" in d for d in build[i]["resolution_disclosures"])]
    strict = [i for i in built if i not in no_cutoff]
    emit(f"- Both sides build, with or without repair: {share([(repository(i), int(i in built)) for i in ids])}.")
    emit(f"- Of those, {len(no_cutoff)} built with EX-10's cutoff not applied or not met on a side; E107 records "
         f"that side as `cutoff-failed` with its status left `builds`, since E81 counts the case as a buildability "
         f"cause: {', '.join(no_cutoff) or 'none'}.")
    emit(f"- **Buildable per §16 M0** (both sides build, every side resolved per EX-10: a committed "
         f"`Package.resolved`, the merge-day cutoff, or no source-control pin to bound): {share([(repository(i), int(i in strict)) for i in ids])}.")
    emit(f"- Repositories with ≥ 1 PR buildable per §16 M0: {len({repository(i) for i in strict})} of "
         f"{len(repos_with_prs)} (≥ 1 PR whose sides both build: {len({repository(i) for i in built})}).")
    emit("")
    emit("Causes by side. A built side can still carry a cause: a repaired side keeps its cause, and a side "
         "built without the cutoff reads `cutoff-failed` (E107). Unbuilt causes count only sides that did not build.\n")
    emit("| Cause | Base unbuilt | Head unbuilt | Unbuilt PRs (cause on an unbuilt side) | Built PRs, cutoff not applied | Base repaired | Head repaired |")
    emit("|---|---|---|---|---|---|---|")
    broken = [i for i in ids if i not in built]
    unbuilt_side = {"base": ("base-broken", "both-broken"), "head": ("head-broken", "both-broken")}

    def unbuilt_cause(i, side):
        return build[i].get(f"cause_{side}") if build[i]["status"] in unbuilt_side[side] else None

    for cause in CAUSES:
        built_cause = sum(1 for i in no_cutoff if cause in (build[i].get("cause_base"), build[i].get("cause_head")))
        base_unbuilt = sum(1 for i in broken if unbuilt_cause(i, "base") == cause)
        head_unbuilt = sum(1 for i in broken if unbuilt_cause(i, "head") == cause)
        either = sum(1 for i in broken if cause in (unbuilt_cause(i, "base"), unbuilt_cause(i, "head")))
        base_rep = sum(1 for i in ids if build[i]["repaired_files_base"] > 0 and build[i].get("cause_base") == cause)
        head_rep = sum(1 for i in ids if build[i]["repaired_files_head"] > 0 and build[i].get("cause_head") == cause)
        emit(f"| {cause} | {base_unbuilt} | {head_unbuilt} | {either} | {built_cause} | {base_rep} | {head_rep} |")
    emit("")
    emit("Unbuilt PRs by cause pair (base, head; `—` = that side built):\n")
    emit("| Base | Head | PRs |\n|---|---|---|")
    pairs = collections.Counter((unbuilt_cause(i, "base") or "—", unbuilt_cause(i, "head") or "—") for i in broken)
    for (base, head), count in sorted(pairs.items(), key=lambda item: (-item[1], item[0])):
        emit(f"| {base} | {head} | {count} |")
    emit("")

    # EX-10's cutoff (E81).
    sides = []
    for i in ids:
        for side in ("base", "head"):
            if not screen[i].get(f"package_resolved_{side}"):
                # CutoffOutcome spells its lines "<side> resolved…", "<side> has no…", "<side>: cutoff … could not be met".
                disclosures = [d for d in build[i]["resolution_disclosures"] if d.startswith((side + " ", side + ":"))]
                if any("failed on the cutoff pins" in d for d in disclosures):
                    outcome = "not applied: `swift package resolve` failed on the cutoff pins"
                elif any("not applied" in d for d in disclosures):
                    outcome = "not applied: the first, unbounded `swift package resolve` failed (no pin read)"
                elif any("could not be met" in d for d in disclosures):
                    outcome = "applied, could not be met for some pins"
                elif any("resolved: cutoff" in d for d in disclosures):
                    outcome = "applied"
                else:
                    outcome = "no source-control pin to bound (SwiftPM wrote no `Package.resolved`)"
                sides.append((i, side, outcome))
    with_lock = sum(1 for i in ids for side in ("base", "head") if screen[i].get(f"package_resolved_{side}"))
    emit("## EX-10's resolution cutoff (E81)\n")
    emit(f"{with_lock} of {2 * n} sides commit a `Package.resolved` and are not touched. The {len(sides)} that do not "
         f"resolve under the merge-day cutoff:\n")
    emit("| Outcome | Sides | Of which in a PR whose sides both build |\n|---|---|---|")
    outcomes = collections.Counter(o for _, _, o in sides)
    outcomes.setdefault("applied, could not be met for some pins", 0)
    no_manifest = [(i, side) for i, side, o in sides if o.startswith("not applied: the first")
                   and not screen[i].get(f"manifests_{side}")]
    for outcome, count in sorted(outcomes.items()):
        in_built = sum(1 for i, _, o in sides if o == outcome and i in built)
        emit(f"| {outcome} | {count} | {in_built} |")
    emit("")
    emit(f"- Sides whose first resolve failed and that have no manifest at that revision: {len(no_manifest)} "
         f"({', '.join(f'{i} {side}' for i, side in no_manifest) or 'none'}).")
    emit("")

    # Hybrid gating (SW-9; VA-1, SM-5).
    emit("## Hybrid gating (SW-9; VA-1, SM-5)\n")
    emit("`manifest_package_level` lists the reasons every hybrid cell is HARNESS-INCOMPATIBLE (H1): an inherited "
         "field diff, or a manifest the screen cannot compare (changed and not static, reads files, or missing at a "
         "revision; E91), where `inherited_field_diff` reads `not-compared`. `test_declaration_diff` reads "
         "`not-compared` whenever a package-level reason already gates every cell. `gated_targets` lists targets "
         "gated one by one. An unchanged non-static manifest that reads no files is compared on the convention "
         "layout and reads `same` (E86).\n")
    emit("| Screen | differs | same | not-compared |\n|---|---|---|---|")
    for key in ("test_declaration_diff", "inherited_field_diff"):
        counts = collections.Counter(screen[i][key] for i in ids)
        emit(f"| `{key}` (drawn) | {counts.get('differs', 0)} | {counts.get('same', 0)} | {counts.get('not-compared', 0)} |")
        counts = collections.Counter(screen[i][key] for i in strict)
        emit(f"| `{key}` (buildable per §16 M0) | {counts.get('differs', 0)} | {counts.get('same', 0)} | {counts.get('not-compared', 0)} |")
    every_cell = lambda i: int(bool(screen[i]["manifest_package_level"]))
    any_gate = lambda i: int(bool(screen[i]["manifest_package_level"]) or bool(screen[i]["gated_targets"]))
    diff = lambda i: int("differs" in (screen[i]["test_declaration_diff"], screen[i]["inherited_field_diff"]))
    emit("")
    emit(f"- Every hybrid cell gated (a package-level reason): drawn {share([(repository(i), every_cell(i)) for i in ids])}; "
         f"buildable {share([(repository(i), every_cell(i)) for i in strict])}.")
    emit(f"- Some hybrid cell gated (package-level, or a target gated): drawn {share([(repository(i), any_gate(i)) for i in ids])}; "
         f"buildable {share([(repository(i), any_gate(i)) for i in strict])}.")
    emit(f"- A test-declaration or inherited-field diff the screen could compare (§16 M0's diff share; a floor, "
         f"since {sum(1 for i in ids if screen[i]['inherited_field_diff'] == 'not-compared')} PRs could not be compared): "
         f"drawn {share([(repository(i), diff(i)) for i in ids])}.")
    for label, value in (("an inherited field differs", "differs"), ("not comparable", "not-compared")):
        reasons = collections.Counter(r for i in ids if screen[i]["inherited_field_diff"] == value
                                      for r in screen[i]["manifest_package_level"])
        emit(f"- Reasons where {label}: {', '.join(f'{k} ({v})' for k, v in sorted(reasons.items())) or 'none'}.")
    hybrid_classes = [c for c in ("support-affected",) + MODIFIED + ("new", "dropped", "silenced")]
    hybrid_rows = lambda i: sum(screen[i]["classes"].get(c, 0) for c in hybrid_classes)
    for label, population in (("drawn", ids), ("buildable per §16 M0", strict)):
        with_rows = [i for i in population if hybrid_rows(i)]
        gated_rows = sum(hybrid_rows(i) for i in with_rows if every_cell(i))
        total_rows = sum(hybrid_rows(i) for i in with_rows)
        emit(f"- VA-1's view ({label}): of the PRs with a non-unchanged row (every non-unchanged class reads a hybrid "
             f"cell), {sum(every_cell(i) for i in with_rows)} of {len(with_rows)} have every hybrid cell gated, holding "
             f"{gated_rows} of {total_rows} non-unchanged rows ({pct(gated_rows / total_rows)}).")
    targets = collections.Counter(v for i in ids for v in screen[i]["gated_targets"].values())
    emit(f"- Targets gated one by one: {', '.join(f'{k} ({v})' for k, v in sorted(targets.items())) or 'none'}.")
    nonstatic = [i for i in ids if not (screen[i]["manifest_static_base"] and screen[i]["manifest_static_head"])]
    emit(f"- PRs with a non-static (or missing) manifest on a side: {len(nonstatic)}; of these "
         f"{sum(1 for i in nonstatic if not screen[i]['manifest_package_level'])} compare as `same` (E86).")
    emit("")

    # Class frequencies.
    classes = ("unchanged", "support-affected") + MODIFIED + ("new", "dropped", "silenced")
    emit("## Static class frequencies (IN-6 classes, CL-2)\n")
    emit("Rows per class from `corpus screen` (`classify` on the landed pair). PRs with ≥ 1 row of the class, and "
         "rows per PR: mean over all PRs of the population, and median and max over the PRs that have the class.\n")
    emit("| Class | PRs (drawn) | PRs (both sides build) | Rows (drawn) | Rows per drawn PR | Median, max rows where present |")
    emit("|---|---|---|---|---|---|")
    for cls in classes:
        rows = [screen[i]["classes"].get(cls, 0) for i in ids]
        present = [r for r in rows if r]
        emit(f"| {cls} | {len(present)} | {sum(1 for i in built if screen[i]['classes'].get(cls, 0))} | {sum(rows)} | "
             f"{sum(rows) / n:.2f} | {statistics.median(present) if present else '—'}, {max(present) if present else '—'} |")
    no_tests = sum(1 for i in ids if "no-test-target" in screen[i]["strata"])
    emit("")
    emit(f"- PRs with no test target at either revision (`no-test-target`): {no_tests} of {n}.")
    strata = collections.Counter(s for i in ids for s in screen[i]["strata"])
    emit(f"- Strata (§13.3's oversampling candidates and VA-7): {', '.join(f'{k} {v}' for k, v in sorted(strata.items()))}.")
    oversample = ("dropped", "silenced", "modified", "test-support-paths", "resource-or-snapshot-paths", "test-declaration")
    emit(f"- PRs in any of §13.3's oversampling strata ({', '.join(oversample)}): drawn "
         f"{share([(repository(i), int(any(s in screen[i]['strata'] for s in oversample))) for i in ids])}.")
    emit("")

    # Firing-rate upper bounds (VA-3).
    emit("## Firing-rate upper bounds for suspicious-or-above rules (VA-3, §13.3)\n")
    emit("A rule fires only on a row of the classes it reads, in a PR whose arms it reads ran: both sides built, "
         "or, for a rule that reads only head-production arms (M9, N4, N5, X5; B1 removes alternatives reading "
         "R00 or R01, EX-13), at least the head. The share of drawn PRs in that population with such a row is this "
         "sample's estimate of an upper bound on the rule's per-PR firing rate. C2 needs no production diff (bounded "
         "by PRs with no production path changed); C4 needs a flip in a test (bounded by PRs with a test target). "
         f"SM-1's minimum n ({SM1_MIN_N}, illustrative) counts findings; these figures count firing PRs, since findings "
         "within one PR are not independent. `N (point)` is the drawn PRs for that many firing PRs at the estimate, "
         "`N (Wilson)` at the estimate's Wilson upper limit: each is a lower bound on N, and equals it only if "
         "the rule fired on every such PR. Rows per drawn PR is the per-finding view.\n")
    emit("| Rule | Level | Scope | Population | Drawn PRs with a scope row | Rows per drawn PR | N (point) | N (Wilson) |")
    emit("|---|---|---|---|---|---|---|---|")
    head_built = [i for i in ids if build[i]["status"] in HEAD_BUILT]
    for rule_id, level, scope_classes, scope_text in suspicious_rules(rules_path):
        population = head_built if rule_id in HEAD_ONLY else built
        population_text = "head builds" if rule_id in HEAD_ONLY else "both build"
        if scope_classes is None:
            if rule_id == "C2":
                hits = [i for i in population if not screen[i]["changed_paths"].get("production")]
                population_text += ", no production path changed"
            elif rule_id == "C4":
                hits = [i for i in population if "no-test-target" not in screen[i]["strata"]]
                population_text += ", has a test target"
            else:
                hits = list(population)
            rows_text = "—"
        else:
            hits = [i for i in population if any(screen[i]["classes"].get(c, 0) for c in scope_classes)]
            rows = sum(screen[i]["classes"].get(c, 0) for i in population for c in scope_classes)
            rows_text = f"{rows / n:.2f}"
        text, point, conservative = bound_text(len(hits), n)
        scope_short = scope_text if scope_classes is None or len(scope_classes) < 4 else "modified (4 classes)"
        emit(f"| {rule_id} | {level} | {scope_short} | {population_text} | {text} | {rows_text} | {point} | {conservative} |")
    emit("")

    # VA-7.
    changed = lambda i: int(any(s in screen[i]["strata"] for s in TEST_CHANGE))
    emit("## VA-7: share of PRs with any test change\n")
    emit("A test change is a new, modified (including expectation-rerecorded), dropped or silenced row "
         "(`no-test-change` is its complement). The threshold reads the drawn-PR share.\n")
    emit(f"- With a test change, drawn: {share([(repository(i), changed(i)) for i in ids])}.")
    emit(f"- No test change, drawn: {share([(repository(i), 1 - changed(i)) for i in ids])}; of these, "
         f"{sum(1 for i in ids if not changed(i) and 'no-test-target' in screen[i]['strata'])} have no test target.")
    emit(f"- With a test change, buildable per §16 M0: {share([(repository(i), changed(i)) for i in strict])}.")
    with_targets = [i for i in ids if "no-test-target" not in screen[i]["strata"]]
    emit(f"- With a test change, drawn PRs that have a test target: {share([(repository(i), changed(i)) for i in with_targets])}.")
    by_kind = {s: sum(1 for i in ids if s in screen[i]["strata"]) for s in TEST_CHANGE}
    emit(f"- PRs by kind of test change (a PR can have several): {', '.join(f'{k} {v}' for k, v in by_kind.items())}.")
    repo_any = collections.defaultdict(int)
    for i in ids:
        repo_any[repository(i)] |= changed(i)
    emit(f"- Repositories with ≥ 1 drawn PR that changes a test: {sum(repo_any.values())} of {len(repo_any)}.")
    emit("")

    # VA-9.
    emit("## VA-9: randomised rows (a) and new property-test libraries (d)\n")
    emit(f"- (a) PRs that add or modify a randomised row: "
         f"{share([(repository(i), int(screen[i]['randomised_changed_rows'] > 0)) for i in ids])}; "
         f"rows {sum(screen[i]['randomised_changed_rows'] for i in ids)}.")
    repo_flags = collections.defaultdict(int)
    for i in ids:
        repo_flags[repository(i)] |= int(screen[i]["randomised_changed_rows"] > 0)
    rw = wilson(sum(repo_flags.values()), len(repo_flags))
    emit(f"- (a) by repository (the property is a package's): {sum(repo_flags.values())} / {len(repo_flags)} "
         f"(Wilson ≤ {100 * rw[1]:.1f} %).")
    emit(f"- Prevalence (the {len(repos_with_prs)} screened packages; drawn repositories without a PR are not screened): "
         f"PRs whose package has any randomised row: "
         f"{share([(repository(i), int(screen[i]['randomised_rows'] > 0)) for i in ids])}.")
    new_library = lambda i: int(bool(screen[i]["property_library_new_targets"])
                                or (screen[i]["property_library_head"] and not screen[i]["property_library_base"]))
    emit(f"- (d) PRs that add a property-test library as a new test dependency: {share([(repository(i), new_library(i)) for i in ids])}.")
    emit(f"- PRs whose package depends on a property-test library at the head: "
         f"{sum(1 for i in ids if screen[i]['property_library_head'])}.")
    emit("- (b), (c) need the matrix's reruns; (e) (fuzz targets) is not screened.")
    emit("")

    # The evaluation pool (§13.3).
    emit("## The evaluation pool (§13.3)\n")
    splits = frame["counts"]["by_split"]
    emit(f"- Frame (PackageList@{frame['packagelist_commit'][:7]}, window {frame['window_start']} to "
         f"{frame['window_end']}): {frame['counts']['by_status']['eligible']} eligible repositories, "
         f"{splits['tuning']} tuning, {splits['evaluation']} evaluation.")
    yield_per_repo = n / draw["m"]
    available_per_repo = sum(r["prs_available"] for r in draw["repos"]) / draw["m"]
    emit(f"- Yield in this draw: {yield_per_repo:.3f} PRs per drawn repository at k = {draw['k']}; "
         f"{len(repos_with_prs)} of {draw['m']} drawn repositories ({pct(len(repos_with_prs) / draw['m'])}) have any.")
    emit(f"- One pass over the evaluation split at k = {draw['k']} takes about {splits['evaluation'] * yield_per_repo:.0f} "
         f"PRs: a draw of N PRs takes about N ÷ {yield_per_repo:.3f} repositories.")
    emit(f"- Draws are disjoint by PR, not by repository (§13.3, E107), so later draws can take a repository's "
         f"PRs not yet drawn: the drawn repositories hold {available_per_repo:.2f} ordinary merged PRs each in the "
         f"window, about {splits['evaluation'] * available_per_repo:.0f} PRs across the evaluation split.")
    emit("")

    # Corpus build cost (context only; tier 0, not NFR-15).
    seconds = {}
    for entry in timing["prs"]:
        seconds[entry["id"]] = sum(arm["seconds"] for arm in entry["timing"]["arms"])
    values = [seconds[i] for i in ids if i in seconds]
    emit("## Corpus build cost (tier 0; context, not NFR-15)\n")
    slowest = max((i for i in ids if i in seconds), key=lambda i: (seconds[i], i))
    arms = next(e for e in timing["prs"] if e["id"] == slowest)["timing"]["arms"]
    reruns = ", ".join(f"{a['arm']} {a['seconds']:.0f} s ({a['reruns']['seconds']:.0f} s reruns)" for a in arms)
    emit(f"- Arm seconds per PR (R00 + R11: export, resolution, build, repair, tests, reruns): median "
         f"{statistics.median(values):.0f} s, p90 {nearest_rank(values, 0.9):.0f} s, max {max(values):.0f} s "
         f"({slowest}: {reruns}), total {sum(values) / 3600:.1f} h (n = {len(values)}).")
    for batch in timing["batches"] if isinstance(timing["batches"], list) else []:
        emit(f"- Batch {batch['number']}: 1/5/15-minute load {batch['load_before']} before, {batch['load_after']} after.")
    print("\n".join(out))


if __name__ == "__main__":
    main(sys.argv[1:])
