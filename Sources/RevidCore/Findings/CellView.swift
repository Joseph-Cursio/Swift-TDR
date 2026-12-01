/// What the rules can see of one read cell (E36, E50). Rules consume only this.
public enum CellView: Hashable, Sendable {
    /// PASS, or XPASS (which matches `P` and also fires U7).
    case green(xpass: Bool)
    /// `atAssertion` only where the channel reports failure sites (NO-4).
    case red(RedKind, atAssertion: Bool)
    case dncUnit
    case skipped
    case xfail
    /// HARNESS-INCOMPATIBLE or INFRA, with the cell's label (H1).
    case harnessOrInfra(String)
    case gated(GateReason)

    /// The view of `armCell` in `arm` (`nil`: no cell).
    public static func make(_ armCell: ArmCell?, arm: Arm, context: CellContext) -> Self {
        guard context.tier.arms.contains(arm) else {
            return .gated(.notInTier(context.tier))
        }
        guard let armCell else {
            return .gated(.armNotRun("no result"))
        }
        let outcome = armCell.cell.outcome
        if let full = armCell.fullRunCell, full.outcome.ruleSymbol != outcome.ruleSymbol {
            return .gated(.selectionDependent(selection: outcome.label, full: full.outcome.label))
        }
        return view(of: outcome, arm: arm, context: context)
    }

    private static func view(of outcome: Outcome, arm: Arm, context: CellContext) -> Self {
        switch outcome {
        case .pass: .green(xpass: false)
        case .xpass: .green(xpass: true)
        case .fail, .error, .crash, .timeout: redView(of: outcome, context: context)
        case .dncUnit: .dncUnit
        case .skipped: .skipped
        case .xfail: .xfail
        case .harnessIncompatible, .infra: .harnessOrInfra(outcome.label)

        case .absent, .notMeaningful, .dncCollateral, .dncTarget, .notRun, .unattributed, .cancelled, .flaky,
             .unconfirmed:
            gatedView(of: outcome, arm: arm, context: context)
        }
    }

    /// The red outcomes; ``view(of:arm:context:)`` passes only those.
    private static func redView(of outcome: Outcome, context: CellContext) -> Self {
        switch outcome {
        case .fail(let site): .red(.fail, atAssertion: context.assertionSite && site == .assertion)
        case .error: .red(.error, atAssertion: false)
        case .crash: .red(.crash, atAssertion: false)
        case .timeout: .red(.timeout, atAssertion: false)
        default: .gated(.outcome(outcome.label))
        }
    }

    /// The gated outcomes; ``view(of:arm:context:)`` passes only those.
    private static func gatedView(of outcome: Outcome, arm: Arm, context: CellContext) -> Self {
        switch outcome {
        case .absent: .gated(.absent)
        case .notMeaningful: .gated(.armNotRun(context.armDetail(arm) ?? "no result"))
        default: .gated(.outcome(outcome.label))
        }
    }

    /// The red kind, when the cell is red.
    public var redKind: RedKind? {
        if case let .red(kind, _) = self {
            return kind
        }
        return nil
    }
}
