/// A named declaration that encloses a changed line on one side (§11.1 `changed_symbols`, E44).
public struct ChangedSymbol: Hashable, Sendable, Codable, Comparable {
    /// The name a reference matches: `rounded`, `Money` (an initializer is named by its type).
    public var name: String
    /// The enclosing type, or the extended type for an extension member.
    public var container: String?
    /// The display form: `rounded()`, `convert(_:rate:)`.
    public var display: String
    /// `function`, `initializer`, `property`, `subscript`, `case`, `type`, `typealias`, `operator`.
    public var kind: String

    public init(name: String, container: String?, display: String, kind: String) {
        self.name = name
        self.container = container
        self.display = display
        self.kind = kind
    }

    /// By name, then container, then display, then kind (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.name, lhs.container ?? "", lhs.display, lhs.kind)
            < (rhs.name, rhs.container ?? "", rhs.display, rhs.kind)
    }
}
