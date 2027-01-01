/// The result of the profile's `assertions_equivalent(a, b)` and literal-input
/// comparison for one matched test (§11.1, CL-3).
public struct BodyComparison: Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable {
        /// Assertions, control flow and inputs equivalent; only structure changed.
        case structural
        /// Assertions or the control flow around them changed, or the answer is unknown.
        case assertive
        /// Assertions equivalent, literal inputs (or `arguments:`) changed.
        case input
    }

    public var kind: Kind
    /// Set for `assertive` only: `stricter`, `looser`, `changed` or `unknown`.
    public var direction: AssertionDirection?
    /// Human-readable reasons, e.g. `#require → #expect`, `new try?`. Shown in reports.
    public var reasons: [String]
    /// E139: the functions whose calls took the place of assertions, so the checks may be in them now.
    public var movedInto: [String] = []

    public init(kind: Kind, direction: AssertionDirection?, reasons: [String]) {
        self.kind = kind
        self.direction = direction
        self.reasons = reasons
    }
}

/// The profile operation that compares the base and head versions of one test.
public protocol BodyComparator: Sendable {
    /// Called only when the body hash or the `arguments:` text differs.
    func compare(base: InventoryEntry, head: InventoryEntry) -> BodyComparison

    /// E142: the functions and properties of the package's production code whose values `test` checks, by name.
    func checkedNames(of test: InventoryEntry) -> Set<String>

    /// E149: whether the type `old` of the package is called `new` at head.
    func isRenamedType(from old: String, to new: String) -> Bool

    /// E143: a value of the inventory, such as one of ``ArgumentsFacts/cases``, as a report shows it.
    func spelled(_ value: String) -> String
}

public extension BodyComparator {
    /// None, for a profile that can't tell.
    func checkedNames(of _: InventoryEntry) -> Set<String> { [] }

    /// Never, for a profile that can't tell.
    func isRenamedType(from _: String, to _: String) -> Bool { false }

    /// As it is.
    func spelled(_ value: String) -> String { value }
}
