/// A raised level and a condition that raises it (N3, X2, X3).
public struct Escalation: Hashable, Sendable, Codable {
    public var condition: EscalationCondition
    public var level: VerdictLevel

    public init(_ condition: EscalationCondition, to level: VerdictLevel) {
        self.condition = condition
        self.level = level
    }
}
