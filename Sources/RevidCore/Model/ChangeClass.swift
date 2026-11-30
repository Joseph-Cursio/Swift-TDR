/// The change class of one test, base → head (§6.4).
///
/// CL-1: every test gets exactly one class, plus flags. Renamed and moved
/// tests are not a class of their own: they are matched across the key change
/// (``TestMatch``) and then classified again by body. Split and merged tests
/// are dropped + new, with a link.
public enum ChangeClass: String, CaseIterable, Hashable, Sendable, Codable {
    /// Same key, same normalised body, test support unchanged.
    case unchanged
    /// Same body, but something it may reach changed. Over-approximated by default (CL-2).
    case supportAffected = "support-affected"
    /// Body differs; assertion set and literal inputs are equivalent.
    case modifiedStructural = "modified-structural"
    /// Assertions added, removed, loosened or tightened, or control flow around them weakened (CL-3).
    /// Also covers `assertions_equivalent = unknown`.
    case modifiedAssertive = "modified-assertive"
    /// Literal inputs to the code under test changed; assertions equivalent. Rules treat it like assertive.
    case modifiedInput = "modified-input"
    /// A golden or snapshot file the test compares against changed. Treated as assertive.
    case expectationRerecorded = "expectation-rerecorded"
    /// Key exists only at head, and nothing matched it.
    case new
    /// Key exists only at base, and nothing matched it.
    case dropped
    /// Newly disabled, skipped, wrapped as a known issue, or no longer discoverable. A disguised drop.
    case silenced

    /// Any of the three modified classes.
    public var isModified: Bool {
        switch self {
        case .modifiedStructural, .modifiedAssertive, .modifiedInput: true
        default: false
        }
    }

    /// Whether rules treat this class as Modified-assertive (§6.4).
    public var isTreatedAsAssertive: Bool {
        switch self {
        case .modifiedAssertive, .modifiedInput, .expectationRerecorded: true
        default: false
        }
    }
}
