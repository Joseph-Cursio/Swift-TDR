/// X3 (E46): the changed base hunks a dropped or silenced row's R10 DNC(unit) diagnostics
/// name. Empty when the diagnostics name no changed symbol.
public struct RowDiagnosticHunks: Hashable, Sendable, Codable, Comparable {
    /// Which row: rows can share a key (E119).
    public var row: RowIdentity
    /// Sorted.
    public var hunks: [HunkID]

    public init(row: RowIdentity, hunks: [HunkID]) {
        self.row = row
        self.hunks = Array(Set(hunks)).sorted()
    }

    /// The diagnostic hunks of `key`'s only row.
    public init(key: TestKey, hunks: [HunkID]) {
        self.init(row: RowIdentity(key: key), hunks: hunks)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.row < rhs.row
    }
}
