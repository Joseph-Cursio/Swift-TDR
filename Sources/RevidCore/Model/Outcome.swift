/// Where a red cell failed, relative to the test body (NO-3).
public enum FailureSite: String, CaseIterable, Hashable, Sendable, Codable {
    /// At an assertion inside the body (`@A` in the rule notation).
    case assertion
    /// In setup: `setUp`, suite `init`, fixtures. Red here on old code gives N1i, not N1.
    case setup
    /// Anywhere else.
    case outside
}

/// The normalised outcome of one cell (§6.5).
///
/// Every native result maps onto exactly one of these (NO-1). An unknown
/// native outcome becomes ``infra(raw:)`` with the raw value kept.
public enum Outcome: Hashable, Sendable {
    // Green
    case pass
    /// A declared known issue did not reproduce. Matches `P` in every rule and also fires U7.
    case xpass

    // Red
    case fail(site: FailureSite)
    /// Uncaught throw.
    case error
    /// Trap or signal, attributed by an isolated rerun (EX-9).
    case crash
    /// The watchdog fired while the test ran alone (SW-20).
    case timeout

    // Declared
    case skipped
    case xfail

    // Non-behavioural
    /// The test's own load unit failed to load, with a diagnostic in its body or context.
    case dncUnit
    /// Excluded because a sibling in the same load unit had a diagnostic.
    case dncCollateral
    /// The whole target failed: link error, unlocated diagnostic, or the repair limit was hit.
    case dncTarget
    case harnessIncompatible(reason: String)
    case notRun
    case unattributed
    case cancelled
    case infra(raw: String?)

    // Indeterminate
    /// Differed across repetitions: `failures` red out of `runs`.
    case flaky(failures: Int, runs: Int)
    /// A flip that has not passed confirmation (EX-7).
    case unconfirmed

    // Structural
    /// The test does not exist in this arm (`—`).
    case absent
    /// Not meaningful in this arm (`·`), e.g. unchanged tests in hybrid arms.
    case notMeaningful

    /// The group column of §6.5.
    public enum Group: String, Hashable, Sendable, Codable {
        case green, red, declared, nonBehavioural, indeterminate, structural
    }

    /// Which group of §6.5 this outcome belongs to.
    public var group: Group {
        switch self {
        case .pass, .xpass:
            .green

        case .fail, .error, .crash, .timeout:
            .red

        case .skipped, .xfail:
            .declared

        case .dncUnit, .dncCollateral, .dncTarget, .harnessIncompatible,
             .notRun, .unattributed, .cancelled, .infra:
            .nonBehavioural

        case .flaky, .unconfirmed:
            .indeterminate

        case .absent, .notMeaningful:
            .structural
        }
    }

    /// The rule-table letter for this outcome, if it has one: `P` (green), `R` (red), `D` (DNC(unit)).
    public var ruleSymbol: Character? {
        switch group {
        case .green: "P"
        case .red: "R"
        default: self == .dncUnit ? "D" : nil
        }
    }

    /// EX-6: whether a rule reads this outcome and `other` differently: another letter, or a known issue
    /// (XFAIL, which has no letter of its own) on one side alone (E127).
    func readsDifferently(from other: Self) -> Bool {
        ruleSymbol != other.ruleSymbol || (self == .xfail) != (other == .xfail)
    }

    /// Whether a rule's `any` wildcard may match this cell (FI-3).
    ///
    /// Wildcards match determinate behavioural outcomes only (P or R kinds);
    /// `D`, declared and non-behavioural cells never match one. A row's XFAIL cells can (`CellStatus`, E127); one
    /// outcome alone can't say so.
    public var matchesWildcard: Bool {
        group == .green || group == .red
    }

    /// Whether the cell is green or red. Declared and `D` cells are behavioural
    /// only for rules that name them, which the rule itself decides (§6.7).
    public var isBehavioural: Bool {
        matchesWildcard
    }

    /// Short text for the terminal table (RP-3). Levels and outcomes are always
    /// written as text, never only colour (RP-9).
    public var label: String {
        switch self {
        case .pass: "PASS"
        case .xpass: "XPASS"
        case .fail(let site): site == .assertion ? "FAIL@A" : "FAIL(\(site.rawValue))"
        case .error: "ERROR"
        case .crash: "CRASH"
        case .timeout: "TIMEOUT"
        case .skipped: "SKIPPED"
        case .xfail: "XFAIL"
        case .dncUnit: "DNC(unit)"
        case .dncCollateral: "DNC(collateral)"
        case .dncTarget: "DNC(target)"
        case .harnessIncompatible(let reason): "HARNESS-INCOMPATIBLE(\(reason))"
        case .notRun: "NOT-RUN"
        case .unattributed: "UNATTRIBUTED"
        case .cancelled: "CANCELLED"
        case .infra: "INFRA"
        case let .flaky(failures, runs): "FLAKY(\(failures)/\(runs))"
        case .unconfirmed: "UNCONFIRMED"
        case .absent: "—"
        case .notMeaningful: "·"
        }
    }
}
