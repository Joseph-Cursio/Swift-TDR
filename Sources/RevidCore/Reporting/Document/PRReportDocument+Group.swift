public extension PRReportDocument {
    /// An NZ-1 group: rows whose primary findings share a cause.
    struct Group: Hashable, Sendable, Encodable {
        public var id: String
        public var rule: RuleID
        public var level: VerdictLevel
        /// `support`, `message`, `hunks` or `reason`.
        public var keyKind: String
        public var keyText: String
        /// Each member's identity and class: a D2 collision's rows share a key.
        public var members: [Member]

        init(_ group: FindingGroup) {
            id = group.id
            rule = group.rule
            level = group.level
            keyKind = group.keyKind
            keyText = group.keyText
            members = group.members.map { Member(id: $0.key, class: $0.changeClass) }
        }
    }

    /// One member of a group.
    struct Member: Hashable, Sendable, Encodable {
        public var id: TestKey
        public var `class`: ChangeClass
    }
}
