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
                let note = Self.note(replacing: verdict.primaryFinding)
                verdict.findings = (verdict.findings + [note]).sorted(by: Finding.precedes)
                verdict.primary = .knownFlaky
            }
            if verdict.level.isFlagged {
                verdict.annotations = Array(Set(verdict.annotations + [Self.annotation])).sorted()
            }
            rows[index].verdict = verdict
        }
        return KnownFlakyOutcome(
            listed: listed.count, demoted: demoted, unmatched: listed.subtracting(matched).sorted()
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
        return note
    }
}
