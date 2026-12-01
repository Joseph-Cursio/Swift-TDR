/// The direction of an assertion change (CL-3), and the profile's
/// `assertions_equivalent(a, b)` answer (§11.1).
public enum AssertionDirection: String, CaseIterable, Hashable, Sendable, Codable {
    case equivalent
    case stricter
    case looser
    case changed
    /// Rules read `unknown` as assertive.
    case unknown
}
