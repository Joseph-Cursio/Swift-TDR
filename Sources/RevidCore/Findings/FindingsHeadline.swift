/// FI-10 and RP-2 after the findings engine (E41): k and its breakdown by primary level, the
/// level counts, held (primary U1) and the other neutral rows.
public struct FindingsHeadline: Hashable, Sendable {
    public var changed: Int?
    public var total: Int
    public var changedByLevel: [LevelCount]
    public var levelCounts: [LevelCount]
    public var held: Int
    public var heldPassedOrSkipped: Int
    public var otherNeutral: Int
    public var discriminating: Int
    public var s4Excluded: Int

    public init(_ rows: [MatrixRow], baseBroken: Bool, lossy: (String) -> Bool) {
        let verdicts = rows.compactMap(\.verdict)
        let changedRows = verdicts.filter(\.countsInK)
        changed = baseBroken ? nil : changedRows.count
        total = rows.count
        changedByLevel = LevelCount.counts(changedRows.map(\.level))
        levelCounts = LevelCount.counts(verdicts.map(\.level).filter(\.isFlagged))
        let heldRows = rows.filter { $0.verdict?.primary == .u01 }
        held = heldRows.count
        heldPassedOrSkipped = heldRows.count { lossy($0.framework) }
        otherNeutral = verdicts.count { $0.level == .neutral && $0.primary != .u01 }
        discriminating = rows.count { row in
            CrossRowAnalysis.isNewOrModified(row)
                && (row.verdict?.findings ?? []).contains { RuleTableValidator.discriminators.contains($0.rule) }
        }
        s4Excluded = verdicts.count { $0.annotations.contains(RowJudge.s4Excluded) }
    }
}
