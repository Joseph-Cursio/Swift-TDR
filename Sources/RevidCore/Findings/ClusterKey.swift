/// One flagged row's NZ-1 key (E48).
public struct ClusterKey: Hashable, Sendable {
    public var rule: RuleID
    public var level: VerdictLevel
    public var kind: String
    public var text: String
    /// E140: the rule's other title, when the finding has it. One line has one title, so such rows stand apart.
    public var title: String?

    public init(rule: RuleID, level: VerdictLevel, kind: String, text: String) {
        self.rule = rule
        self.level = level
        self.kind = kind
        self.text = text
    }

    /// The group ID: rule, then the first 8 hex digits of the key's SHA-256.
    public var groupID: String {
        let other = title.map { "|\($0)" } ?? ""
        let digest = ContentHash.sha256("\(rule.rawValue)|\(level.rawValue)|\(kind)|\(text)\(other)")
        return "\(rule.rawValue)-\(digest.prefix(8))"
    }
}
