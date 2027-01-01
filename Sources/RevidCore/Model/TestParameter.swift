/// E149: one parameter of a parameterised test, as its body sees it.
public struct TestParameter: Hashable, Sendable {
    /// The name that the body uses; the argument label is none of its business.
    public var name: String
    /// The type's tokens, without what can't change a value, such as `@Sendable`.
    public var type: [String]
    /// The type as a report shows it.
    public var spelling: String

    /// The spelling doesn't count.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.name == rhs.name && lhs.type == rhs.type
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(type)
    }

    public init(name: String, type: [String], spelling: String) {
        self.name = name
        self.type = type
        self.spelling = spelling
    }
}
