/// What a reference names.
public enum ReferenceKind: String, CaseIterable, Hashable, Sendable {
    /// An area-prefixed PRD requirement ID such as `SW-13` or `SW-16a`.
    case requirement
    /// An implementation decision: `D1`... in the classification decisions, `E1`... in the
    /// execution decisions.
    case decision
    /// A PRD section such as `§12.6` or `§A.1`.
    case section
}
