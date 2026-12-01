/// Why a cell stops a rule (§6.7, E36, E39, E41). Every text names the arm.
public enum GateReason: Hashable, Sendable {
    /// FLAKY, UNCONFIRMED, DNC(collateral), DNC(target), NOT-RUN, UNATTRIBUTED, CANCELLED: the label.
    case outcome(String)
    /// The test does not exist in this arm's test tree.
    case absent
    /// The arm is outside the tier that ran (EX-1).
    case notInTier(Tier)
    /// The arm did not run, with its status detail.
    case armNotRun(String)
    /// EX-6: the selection run and the full run read different rule symbols.
    case selectionDependent(selection: String, full: String)

    /// The reason as the report prints it, e.g. `R01 not run (tier 0)`.
    public func text(_ arm: Arm) -> String {
        switch self {
        case .outcome(let label):
            "\(arm.rawValue) \(label)"

        case .absent:
            "\(arm.rawValue) absent"

        case .notInTier(let tier):
            "\(arm.rawValue) not run (tier \(tier.rawValue))"

        case .armNotRun(let detail):
            "\(arm.rawValue) not run (\(detail))"

        case let .selectionDependent(selection, full):
            "\(arm.rawValue) selection-dependent (selection \(selection), full run \(full))"
        }
    }

    /// NZ-1's reason kind for gate groups.
    public var kind: String {
        switch self {
        case .outcome(let label): String(label.prefix { $0 != "(" })
        case .absent: "absent"
        case .notInTier: "not-in-tier"
        case .armNotRun: "arm-not-run"
        case .selectionDependent: "selection-dependent"
        }
    }
}
