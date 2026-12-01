/// E46: the facts each row takes from the others, read after pass 1.
///
/// The claimed hunks are the links of rows that match N1, M3, M5 or M10. These rules read no
/// cross-row fact (``RuleTableValidator``), so pass 1 and pass 2 claim the same hunks.
public enum CrossRowAnalysis {
    /// E46: each row's cross-row facts, in `rows` order; `firstPass` is pass 1's evaluation of each row.
    public static func facts(
        rows: [MatrixRow], firstPass: [RowEvaluation], context: FindingsContext
    ) -> [CrossRowFacts] {
        let linkage = context.linkage
        var claimedBy: [HunkID: [TestKey]] = [:]
        for (row, evaluation) in zip(rows, firstPass)
        where RuleTableValidator.discriminators.contains(where: evaluation.matches) {
            for link in linkage.links(of: row.key, changeClass: row.changeClass) {
                claimedBy[link.hunk, default: []].append(row.key)
            }
        }
        let linkedByEdited = Set(rows.filter(isNewOrModified).flatMap { row in
            linkage.links(of: row.key, changeClass: row.changeClass).map(\.hunk)
        })
        let testOnly = context.productionDiff.testOnly
        return rows.map { row in
            var facts = CrossRowFacts()
            let hunks = linkage.links(of: row.key, changeClass: row.changeClass).map(\.hunk)
            if row.changeClass == .new {
                let unclaimed = hunks.filter { claimedBy[$0] == nil }
                if let first = unclaimed.first {
                    let more = unclaimed.count > 1 ? " and \(unclaimed.count - 1) more" : ""
                    facts.escalations[.linksUnclaimedHunk] = "links \(first)\(more), which no N1/M3/M5/M10 row links"
                }
            }
            guard [.dropped, .silenced].contains(row.changeClass) else {
                return facts
            }
            facts.replacement = replacement(row, hunks: hunks, claimedBy: claimedBy, linkage: linkage)
            if testOnly {
                facts.escalations[.testOnlyPR] = "the PR has no production diff"
            }
            facts.diagnosticHunks = linkage.diagnosticHunks(of: row.key)
            if let named = facts.diagnosticHunks, let first = named.first,
               named.allSatisfy({ !linkedByEdited.contains($0) }) {
                facts.escalations[.diagnosticHunksUnlinked] = "its R10 diagnostics name \(first)"
                    + (named.count > 1 ? " and \(named.count - 1) more" : "") + ", which no new or modified test links"
            }
            return facts
        }
    }

    /// X1r: the claimed rows, and the `possible-split` partners, that share a hunk with `row`.
    static func replacement(
        _ row: MatrixRow, hunks: [HunkID], claimedBy: [HunkID: [TestKey]], linkage: LinkageReport
    ) -> FindingLinks? {
        let replacements = hunks.flatMap { claimedBy[$0] ?? [] }.filter { $0 != row.key }
        let own = Set(hunks)
        // A split partner is a row on the other side: never this dropped or silenced row itself,
        // which shares its key with the New row of a D2 collision.
        let partners = row.facts.links.filter { $0.kind == .possibleSplit }.map(\.target).filter { target in
            linkage.rows.contains { entry in
                entry.key == target && ![.dropped, .silenced].contains(entry.changeClass)
                    && entry.links.contains { own.contains($0.hunk) }
            }
        }
        let links = FindingLinks(replacement: replacements, split: partners)
        return links.isEmpty ? nil : links
    }

    static func isNewOrModified(_ row: MatrixRow) -> Bool {
        row.changeClass == .new || row.changeClass.isModified || row.changeClass == .expectationRerecorded
    }
}
