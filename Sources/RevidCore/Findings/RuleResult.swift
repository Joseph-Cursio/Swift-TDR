/// One rule's verdict on one row (E36).
public enum RuleResult: Hashable, Sendable {
    case matched(ResolvedAlternative)
    case stopped([StopCell])
    case notMatched
}
