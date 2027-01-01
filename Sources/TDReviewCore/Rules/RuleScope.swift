/// Where a rule applies (E34).
public enum RuleScope: Hashable, Sendable {
    /// Test rows of these classes.
    case rows([ChangeClass])
    /// Every test row (U7, H1).
    case allRows
    /// B1: every row under EX-13.
    case baseBroken
    /// Z1: a row no other rule matches.
    case catchAll
    /// C1a, C1b: one row per production hunk.
    case hunks
    /// C5: an annotation on FLAKY or UNCONFIRMED rows.
    case annotation
    /// C2, C3, C4, CR1.
    case run(RunCondition)

    /// The classes of a row-scoped rule; empty for the others.
    public var classes: [ChangeClass] {
        switch self {
        case .rows(let classes): classes
        case .allRows: ChangeClass.allCases
        default: []
        }
    }
}
