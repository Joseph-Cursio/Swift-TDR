/// NZ-1: rows whose primary findings share a cause, reported once with a count. Members stay
/// in the JSON.
public struct FindingGroup: Hashable, Sendable, Codable, Comparable {
    /// `<rule>-<first 8 hex of the key's SHA-256>`: stable across runs.
    public var id: String
    public var rule: RuleID
    public var level: VerdictLevel
    /// `support`, `message`, `hunks` or `reason`.
    public var keyKind: String
    public var keyText: String
    /// Sorted; a member is a row and its class, so same-key rows stay apart (D2, E119).
    public var members: [GroupMember]

    public init(
        id: String, rule: RuleID, level: VerdictLevel, keyKind: String, keyText: String, members: [GroupMember]
    ) {
        self.id = id
        self.rule = rule
        self.level = level
        self.keyKind = keyKind
        self.keyText = keyText
        self.members = members.sorted()
    }

    public var count: Int { members.count }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.level, lhs.rule, lhs.keyText) < (rhs.level, rhs.rule, rhs.keyText)
    }
}
