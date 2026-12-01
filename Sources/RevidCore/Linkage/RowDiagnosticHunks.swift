/// X3 (E46): the changed base hunks a dropped or silenced row's R10 DNC(unit) diagnostics
/// name. Empty when the diagnostics name no changed symbol.
public struct RowDiagnosticHunks: Hashable, Sendable, Codable, Comparable {
    public var key: TestKey
    /// Sorted.
    public var hunks: [HunkID]

    public init(key: TestKey, hunks: [HunkID]) {
        self.key = key
        self.hunks = Array(Set(hunks)).sorted()
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.key < rhs.key
    }
}
