/// One row of an NZ-1 group: which row, and its class, since a D2 collision's Dropped and New rows
/// share a key.
public struct GroupMember: Hashable, Sendable, Codable, Comparable {
    /// Which row: rows can share a key and a class (E119).
    public var row: RowIdentity
    public var changeClass: ChangeClass

    public var key: TestKey { row.key }

    public init(_ row: MatrixRow) {
        self.row = row.identity
        changeClass = row.changeClass
    }

    /// By key, then class, then lines (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.key, lhs.changeClass.rawValue, lhs.row) < (rhs.key, rhs.changeClass.rawValue, rhs.row)
    }
}
