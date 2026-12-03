/// E106: an assertion helper's identity, the same at both revisions: its test module, suite path
/// and base name. Agreement between the revisions is decided on it.
struct AssertionHelperID: Hashable, Comparable, Sendable {
    var module: String
    var suitePath: [String]
    var name: String

    /// `Suite.Nested.name`, how reports and the fold name the helper.
    var spelled: String {
        (suitePath + [name]).joined(separator: ".")
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.module, lhs.spelled) < (rhs.module, rhs.spelled)
    }
}
