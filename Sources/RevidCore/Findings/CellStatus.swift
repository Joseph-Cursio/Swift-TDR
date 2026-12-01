/// One constraint's verdict on one cell (E36).
public enum CellStatus: Hashable, Sendable {
    case match
    /// The cell is readable (green or red, or a named D or declared cell) and rejected.
    case mismatch
    case stop(StopCell)

    /// `predicate` on `view` in `arm`. `named`: arms whose D or declared value a matched rule
    /// names, which read as mismatches for every other rule.
    public static func of(_ predicate: CellPredicate, _ view: CellView, arm: Arm, named: Set<Arm>) -> Self {
        if predicate.isPresence {
            return presence(predicate, view)
        }
        switch view {
        case .green:
            return [.pass, .any, .anyOrD].contains(predicate) ? .match : .mismatch

        case let .red(_, atAssertion):
            return red(predicate, atAssertion: atAssertion)

        case .dncUnit:
            return predicate.namesD ? .match : unnamed(arm, "DNC(unit)", named: named)

        case .skipped:
            return predicate == .skipped ? .match : unnamed(arm, "SKIPPED", named: named)

        case .xfail:
            return predicate == .xfail ? .match : unnamed(arm, "XFAIL", named: named)

        case .harnessOrInfra(let label):
            return .stop(StopCell(arm: arm, text: "\(arm.rawValue) \(label)", isHarness: true, kind: "harness"))

        case .gated(let reason):
            return .stop(StopCell(arm: arm, text: reason.text(arm), isHarness: false, kind: reason.kind))
        }
    }

    private static func presence(_ predicate: CellPredicate, _ view: CellView) -> Self {
        switch (predicate, view) {
        case (.xpass, .green(xpass: true)), (.harnessOrInfra, .harnessOrInfra): .match
        default: .mismatch
        }
    }

    private static func red(_ predicate: CellPredicate, atAssertion: Bool) -> Self {
        switch predicate {
        case .red, .any, .anyOrD: .match
        case .rAtAssertion: atAssertion ? .match : .mismatch
        case .rNotAtAssertion: atAssertion ? .mismatch : .match
        default: .mismatch
        }
    }

    private static func unnamed(_ arm: Arm, _ label: String, named: Set<Arm>) -> Self {
        named.contains(arm)
            ? .mismatch
            : .stop(StopCell(arm: arm, text: "\(arm.rawValue) \(label)", isHarness: false, kind: label))
    }
}
