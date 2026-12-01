/// FI-1 and E37: the primary finding is the highest level, then the lowest rule ID, among the
/// findings that are not B1, H1 or the gate, unless a rule the gate stopped could reach a
/// strictly more severe level. Then the row is Indeterminate: the best of B1, H1 and the gate
/// (§6.7: "any other row becomes Indeterminate(reason)"). With no match: the best of those,
/// else Z1.
public enum PrimarySelector {
    /// FI-1, E37: the primary rule among `findings`; `stoppedLevels` are the levels the gate stopped.
    public static func select(_ findings: [Finding], stoppedLevels: [VerdictLevel]) -> RuleID {
        let gateKind = findings.filter(\.rule.isGateType).sorted(by: Finding.precedes)
        let nonGate = findings.filter { !$0.rule.isGateType && $0.rule != .z01 }.sorted(by: Finding.precedes)
        guard let best = nonGate.first else {
            return gateKind.first?.rule ?? .z01
        }
        if let ceiling = stoppedLevels.min(), ceiling < best.level, let gate = gateKind.first {
            return gate.rule
        }
        return best.rule
    }
}
