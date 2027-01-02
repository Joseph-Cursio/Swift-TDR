/// A row fact a rule needs beside its cells (E34). Facts are always known, so a failed fact
/// constraint makes the rule not match, never stop (E36).
public enum FactConstraint: Hashable, Sendable {
    /// M1, M2, M2s: the edit kind is one of these.
    case edit(Set<EditKind>)
    /// X1 (`false`), X1r (`true`): a cross-row replacement link (E46).
    case replacement(Bool)
    /// X6 (`true`), X1 to X5 (`false`): the head no longer has the removed test's target (E155).
    case targetIsRemoved(Bool)
    /// U10: the row's known issues read as passes, so the test passes nowhere without one (E127).
    case knownIssuePasses
}
