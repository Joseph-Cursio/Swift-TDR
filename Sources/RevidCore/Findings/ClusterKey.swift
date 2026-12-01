/// One flagged row's NZ-1 key (E48).
public struct ClusterKey: Hashable, Sendable {
    public var rule: RuleID
    public var level: VerdictLevel
    public var kind: String
    public var text: String

    public init(rule: RuleID, level: VerdictLevel, kind: String, text: String) {
        self.rule = rule
        self.level = level
        self.kind = kind
        self.text = text
    }

    /// The group ID: rule, then the first 8 hex digits of the key's SHA-256.
    public var groupID: String {
        let digest = ContentHash.sha256("\(rule.rawValue)|\(level.rawValue)|\(kind)|\(text)")
        return "\(rule.rawValue)-\(digest.prefix(8))"
    }
}
