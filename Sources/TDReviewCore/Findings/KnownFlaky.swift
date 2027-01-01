/// CF-2 (E60): the known-flaky list is an input, never inferred, and a prior never creates a
/// verdict. A listed row whose outcome changed (it counts in FI-10's k) leaves k, and its primary
/// becomes a `known-flaky` note that keeps the finding's evidence, links and where-to-look; the
/// replaced finding stays recorded. A row that did not change outcome keeps its verdict. Every
/// flagged listed row carries the `known-flaky (CF-2)` annotation. A row is listed by its key or,
/// when the PR renamed or moved it, its base key: the list is the base commit's (E57).
struct KnownFlaky {
    static let annotation = "known-flaky (CF-2)"

    let listed: Set<String>

    init(listed: [String]) {
        self.listed = Set(listed)
    }

    /// Demotes the listed rows of `rows` in place and says what it did.
    func apply(to rows: inout [MatrixRow]) -> KnownFlakyOutcome {
        guard !listed.isEmpty else {
            return KnownFlakyOutcome()
        }
        var demoted = 0
        var quieted: [(finding: Finding, test: KnownFlakyOutcome.QuietedTest)] = []
        var matched: Set<String> = []
        for index in rows.indices {
            let names = listedNames(rows[index])
            guard !names.isEmpty, var verdict = rows[index].verdict else {
                continue
            }
            matched.formUnion(names)
            if verdict.countsInK {
                verdict.countsInK = false
                demoted += 1
                let replaced = verdict.primaryFinding
                if replaced.level <= .suspicious {
                    quieted.append((replaced, Self.quieted(rows[index], finding: replaced)))
                }
                let note = Self.note(replacing: replaced)
                verdict.findings = (verdict.findings + [note]).sorted(by: Finding.precedes)
                verdict.primary = .knownFlaky
            }
            if verdict.level.isFlagged {
                verdict.annotations = Array(Set(verdict.annotations + [Self.annotation])).sorted()
            }
            rows[index].verdict = verdict
        }
        var outcome = KnownFlakyOutcome(
            listed: listed.count, demoted: demoted, unmatched: listed.subtracting(matched).sorted()
        )
        quieted.sort { lhs, rhs in
            lhs.finding.level != rhs.finding.level
                ? lhs.finding.level < rhs.finding.level : lhs.test.key < rhs.test.key
        }
        outcome.quieted = quieted.map(\.test)
        return outcome
    }

    private static func quieted(_ row: MatrixRow, finding: Finding) -> KnownFlakyOutcome.QuietedTest {
        let arms = Set(finding.evidence.map(\.arm))
        // A cell the finding doesn't read can be FLAKY, and then the test isn't steady, whatever the others say.
        let isFlaky = row.cells.contains { if case .flaky = $0.cell.outcome { true } else { false } }
        let runs = isFlaky ? [1] : row.cells.filter { arms.contains($0.arm) }.map(\.runs)
        return KnownFlakyOutcome.QuietedTest(
            key: row.key, finding: finding.label, fewestRuns: runs.min() ?? 1, mostRuns: runs.max() ?? 1
        )
    }

    /// The listed names `row` answers to: its key and its base key.
    func listedNames(_ row: MatrixRow) -> Set<String> {
        Set([row.key, row.baseKey].compactMap { $0?.description }).intersection(listed)
    }

    /// Whether `row` is on the list (run-level rules leave it out: C2).
    func contains(_ row: MatrixRow) -> Bool {
        !listedNames(row).isEmpty
    }

    /// The note that stands in for `finding`: its evidence, links and places, at `note`.
    static func note(replacing finding: Finding) -> Finding {
        var note = Finding(
            rule: .knownFlaky,
            level: .note,
            title: "Known flaky (CF-2): \(finding.rule.rawValue) \(finding.title) demoted",
            whyFlagged: "The test is on the known-flaky list (CF-2) and its outcome changed, so \(finding.label) "
                + "would apply",
            whyBenign: "The change is the flakiness the list records. While the test is listed, a real regression "
                + "in it reads this way too"
        )
        note.evidence = finding.evidence
        note.links = finding.links
        note.whereToLook = finding.whereToLook
        note.annotations = finding.annotations
        note.remarks = finding.remarks
        return note
    }
}
