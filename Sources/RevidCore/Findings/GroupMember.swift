/// One row of an NZ-1 group: its key and its class, since a D2 collision's Dropped and New rows
/// share a key.
public struct GroupMember: Hashable, Sendable, Codable, Comparable {
    public var key: TestKey
    public var changeClass: ChangeClass

    public init(key: TestKey, changeClass: ChangeClass) {
        self.key = key
        self.changeClass = changeClass
    }

    /// By key, then class (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.key, lhs.changeClass.rawValue) < (rhs.key, rhs.changeClass.rawValue)
    }
}
