/// E46: the facts each row takes from the others, read after pass 1.
///
/// The claimed hunks are the links of rows that match N1, N6, M3, M5 or M10. These rules read no
/// cross-row fact (``RuleTableValidator``), so pass 1 and pass 2 claim the same hunks. A row with a known issue
/// not seen on the old code claims its hunks, but doesn't replace a dropped test (E127): the issue may be what
/// that test would have found.
public enum CrossRowAnalysis {
    /// E46: each row's cross-row facts, in `rows` order; `firstPass` is pass 1's evaluation of each row.
    public static func facts(
        rows: [MatrixRow], firstPass: [RowEvaluation], context: FindingsContext
    ) -> [CrossRowFacts] {
        let linkage = context.linkage
        var claimedBy: [HunkID: [RowIdentity]] = [:]
        let withNewKnownIssue = Set(rows.filter(\.hasNewKnownIssue).map(\.identity))
        for (row, evaluation) in zip(rows, firstPass)
        where RuleTableValidator.discriminators.contains(where: evaluation.matches) {
            for link in linkage.links(of: row.identity, changeClass: row.changeClass) {
                claimedBy[link.hunk, default: []].append(row.identity)
            }
        }
        let linkedByEdited = Set(rows.filter(isNewOrModified).flatMap { row in
            linkage.links(of: row.identity, changeClass: row.changeClass).map(\.hunk)
        })
        let diff = context.productionDiff
        let passing = Set(rows.filter { $0.outcome(.r11) == .pass }.compactMap(\.headKey))
        let replaced = replacedTests(rows, firstPass: firstPass)
        let unproven = unprovenTests(rows, linkage: linkage)
        return zip(rows, firstPass).map { row, evaluation in
            var facts = CrossRowFacts()
            let hunks = linkage.links(of: row.identity, changeClass: row.changeClass).map(\.hunk)
            if row.changeClass == .new {
                facts.mayReplace = replaced[row.key] ?? []
                facts.escalations[.linksUnclaimedHunk] = unclaimed(hunks.filter { claimedBy[$0] == nil })
            }
            guard [.dropped, .silenced].contains(row.changeClass) else {
                return facts
            }
            facts.targetIsRemoved = context.targetIsRemoved(row)
            facts.mayBeReplacedBy = row.facts.possibleReplacements.filter(passing.contains)
            facts.mayRunIn = row.facts.callersOfItsBody.filter(passing.contains)
            facts.replacement = replacement(
                row, hunks: hunks, claimedBy: claimedBy, linkage: linkage, except: withNewKnownIssue
            )
            if row.changeClass == .dropped, evaluation.matches(.x01) {
                facts.unprovenTests = Set(hunks.flatMap { unproven[$0] ?? [] }).sorted()
            }
            if diff.testOnly {
                facts.escalations[.testOnlyPR] = "the PR has no production diff"
                    + (context.outsidePaths.isEmpty ? "" : " in this package")
                    + (diff.uncountedNote.map { ": \($0)" } ?? "")
            }
            if row.facts.isSwitchedOff {
                facts.escalations[.switchedOff] = "switched off, though it passes on the new code"
            }
            facts.diagnosticHunks = linkage.diagnosticHunks(of: row.identity)
            facts.escalations[.diagnosticHunksUnlinked] = unlinked(facts.diagnosticHunks ?? [], among: linkedByEdited)
            return facts
        }
    }

    /// N3: why `hunks`, which no row that shows a change links, raise it.
    private static func unclaimed(_ hunks: [HunkID]) -> String? {
        hunks.first.map { first in
            "links \(first)" + (hunks.count > 1 ? " and \(hunks.count - 1) more" : "")
                + ", which no N1/N6/M3/M5/M10 row links"
        }
    }

    /// X3: why `named`, the hunks the R10 diagnostics name, raise it: no new or modified row links any.
    private static func unlinked(_ named: [HunkID], among linkedByEdited: Set<HunkID>) -> String? {
        guard let first = named.first, named.allSatisfy({ !linkedByEdited.contains($0) }) else {
            return nil
        }
        return "its R10 diagnostics name \(first)" + (named.count > 1 ? " and \(named.count - 1) more" : "")
            + ", which no new or modified test links"
    }

    /// X1r: the claimed rows, and the `possible-split` partners, that share a hunk with `row`,
    /// but for `excluded`.
    static func replacement(
        _ row: MatrixRow,
        hunks: [HunkID],
        claimedBy: [HunkID: [RowIdentity]],
        linkage: LinkageReport,
        except excluded: Set<RowIdentity>
    ) -> FindingLinks? {
        let replacements = hunks.flatMap { claimedBy[$0] ?? [] }
            .filter { $0 != row.identity && !excluded.contains($0) }
            .map(\.key)
        let own = Set(hunks)
        // A split partner is a head test nothing matched (D2), so a New row: never this dropped or silenced
        // row itself, nor another overload that shares the partner's key (E119).
        let partners = row.facts.links.filter { split in
            split.kind == .possibleSplit && linkage.rows.contains { entry in
                isPartner(entry, of: split) && !excluded.contains(entry.row)
                    && entry.links.contains { own.contains($0.hunk) }
            }
        }
        let links = FindingLinks(replacement: replacements, split: partners.map(\.target))
        return links.isEmpty ? nil : links
    }

    /// E140: by hunk, the New rows that link it and pass on the old code (R01) and on the new (R11).
    private static func unprovenTests(_ rows: [MatrixRow], linkage: LinkageReport) -> [HunkID: [TestKey]] {
        var tests: [HunkID: [TestKey]] = [:]
        for row in rows where row.changeClass == .new && row.outcome(.r01) == .pass && row.outcome(.r11) == .pass {
            for link in linkage.links(of: row.identity, changeClass: .new) {
                tests[link.hunk, default: []].append(row.key)
            }
        }
        return tests
    }

    /// E142: by the key of a new test, the dropped tests that read X2 and that it may replace, sorted.
    private static func replacedTests(_ rows: [MatrixRow], firstPass: [RowEvaluation]) -> [TestKey: [TestKey]] {
        var tests: [TestKey: [TestKey]] = [:]
        for (row, evaluation) in zip(rows, firstPass) where row.changeClass == .dropped && evaluation.matches(.x02) {
            for replacement in row.facts.possibleReplacements {
                tests[replacement, default: []].append(row.key)
            }
        }
        return tests.mapValues { $0.sorted() }
    }

    /// Whether `entry` is a New row that `split` names, by its lines where both sides give them.
    private static func isPartner(_ entry: RowHunkLinks, of split: RowLink) -> Bool {
        guard entry.key == split.target, [.new, nil].contains(entry.changeClass) else {
            return false
        }
        guard let span = entry.row.headSpan, !split.targetSpans.isEmpty else {
            return true
        }
        return split.targetSpans.contains(span)
    }

    static func isNewOrModified(_ row: MatrixRow) -> Bool {
        row.changeClass == .new || row.changeClass.isModified || row.changeClass == .expectationRerecorded
    }
}
