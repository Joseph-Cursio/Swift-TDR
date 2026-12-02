/// FI-1 and E37: the primary finding is the highest level, then the lowest rule ID, among the
/// findings that are not B1, H1 or the gate, unless a rule the gate stopped could reach a
/// strictly more severe level. Then the row is Indeterminate: the best of B1, H1 and the gate
/// (§6.7: "any other row becomes Indeterminate(reason)"). With no match: the best of those,
/// else Z1.
///
/// E100 (amends E37): among B1, H1 and the gate at one level, a gate finding naming a cell of an arm
/// whose head build failed comes after B1 and before H1, so the row names the failed build rather
/// than a harness limit beside it. This departs from FI-1's lowest rule ID in favour of §6.7 (`gate`
/// is not a §7.7 rule). With no such arm the order is E37's: B1, H1, then the gate.
public enum PrimarySelector {
    /// FI-1, E37, E100: the primary rule among `findings`; `stoppedLevels` are the levels the gate
    /// stopped, and `buildFailed` holds the arms of a failed head build (``HeadBuildFailure/arms``).
    public static func select(
        _ findings: [Finding], stoppedLevels: [VerdictLevel], buildFailed: Set<Arm> = []
    ) -> RuleID {
        let gateKind = findings.filter(\.rule.isGateType).sorted { lhs, rhs in
            guard lhs.level == rhs.level else {
                return lhs.level < rhs.level
            }
            let (left, right) = (rank(lhs, buildFailed: buildFailed), rank(rhs, buildFailed: buildFailed))
            return left != right ? left < right : lhs.rule < rhs.rule
        }
        let nonGate = findings.filter { !$0.rule.isGateType && $0.rule != .z01 }.sorted(by: Finding.precedes)
        guard let best = nonGate.first else {
            return gateKind.first?.rule ?? .z01
        }
        if let ceiling = stoppedLevels.min(), ceiling < best.level, let gate = gateKind.first {
            return gate.rule
        }
        return best.rule
    }

    /// E100: B1, then a gate finding with an evidence cell of a build-failed head arm, then H1, then
    /// any other gate finding; without such an arm, the rule-ID order (B1, H1, gate).
    static func rank(_ finding: Finding, buildFailed: Set<Arm>) -> Int {
        switch finding.rule {
        case .b01:
            0

        case .gate where finding.evidence.contains { buildFailed.contains($0.arm) }:
            1

        case .h01:
            2

        default:
            3
        }
    }
}
