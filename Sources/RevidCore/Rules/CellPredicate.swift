/// What a rule accepts in one cell (§7.7 notation, FI-3).
public enum CellPredicate: String, Hashable, Sendable, Codable {
    /// `P`: PASS or XPASS.
    case pass = "P"
    /// `R`: FAIL, ERROR, CRASH or TIMEOUT.
    case red = "R"
    /// `R@A`: red at an assertion.
    case rAtAssertion = "R@A"
    /// Red anywhere but at an assertion (N1i).
    case rNotAtAssertion = "R(not @A)"
    /// `any`: P or R only (FI-3).
    case any
    /// `D`: DNC(unit).
    case dnc = "D"
    /// `{any, D}` (M6, M7).
    case anyOrD = "{any, D}"
    case skipped = "SKIPPED"
    case xfail = "XFAIL"
    /// XFAIL with a known issue not seen on the old code (N7, E127).
    case newKnownIssue = "XFAIL(new code only)"
    /// Presence: the cell is XPASS (U7). Matches or mismatches, never stops (E36).
    case xpass = "XPASS"
    /// Presence: the cell is HARNESS-INCOMPATIBLE or INFRA (H1). Never stops.
    case harnessOrInfra = "HI or INFRA"

    /// A presence predicate never stops a rule (E36).
    public var isPresence: Bool {
        self == .xpass || self == .harnessOrInfra
    }

    /// Whether the predicate admits a pass.
    public var takesPass: Bool {
        [.pass, .any, .anyOrD].contains(self)
    }

    /// Whether the predicate admits DNC(unit).
    public var namesD: Bool {
        self == .dnc || self == .anyOrD
    }

    /// Whether the predicate names XFAIL.
    public var namesKnownIssue: Bool {
        self == .xfail || self == .newKnownIssue
    }

    /// Whether the predicate admits a declared outcome.
    public var namesDeclared: Bool {
        self == .skipped || namesKnownIssue
    }
}
