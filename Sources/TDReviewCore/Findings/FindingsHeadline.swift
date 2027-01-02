/// FI-10 and RP-2 after the findings engine (E41): k and its breakdown by primary level, the
/// level counts, held (primary U1) and the other neutral rows.
public struct FindingsHeadline: Hashable, Sendable {
    /// B1: no change of outcome is counted.
    public var baseBroken: Bool
    /// E100: R11's own build failed, so no change of outcome is counted either.
    public var headBroken: Bool
    /// E153: no test could be compared, so none is counted as changed.
    public var nothingCompared: Bool
    /// `nil` under B1, a failed head build (E100) or when nothing was compared (E153).
    public var changed: Int?
    public var total: Int
    public var changedByLevel: [LevelCount]
    public var levelCounts: [LevelCount]
    public var held: Int
    public var heldPassedOrSkipped: Int
    public var otherNeutral: Int
    public var discriminating: Int
    public var s4Excluded: Int

    public init(
        _ rows: [MatrixRow],
        baseBroken: Bool,
        headBroken: Bool = false,
        nothingCompared: Bool = false,
        lossy: (String) -> Bool
    ) {
        let verdicts = rows.compactMap(\.verdict)
        let changedRows = verdicts.filter(\.countsInK)
        self.baseBroken = baseBroken
        self.headBroken = headBroken
        self.nothingCompared = nothingCompared
        changed = baseBroken || headBroken || nothingCompared ? nil : changedRows.count
        total = rows.count
        changedByLevel = LevelCount.counts(changedRows.map(\.level))
        levelCounts = LevelCount.counts(verdicts.map(\.level).filter(\.isFlagged))
        let heldRows = rows.filter { $0.verdict?.primary == .u01 }
        held = heldRows.count
        heldPassedOrSkipped = heldRows.count { lossy($0.framework) }
        otherNeutral = verdicts.count { $0.level == .neutral && $0.primary != .u01 }
        discriminating = rows.count { LeadOrder.discriminatingRule($0) != nil }
        s4Excluded = verdicts.count { $0.annotations.contains(RowJudge.s4Excluded) }
    }
}
