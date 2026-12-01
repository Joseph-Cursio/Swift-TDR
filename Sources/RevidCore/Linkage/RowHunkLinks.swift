/// The hunks one test row links to (WL-1).
public struct RowHunkLinks: Hashable, Sendable, Codable, Comparable {
    public var key: TestKey
    /// The row's class: a D2 collision leaves a Dropped and a New row with the same key, and
    /// each keeps its own links. `nil` matches any class.
    public var changeClass: ChangeClass?
    /// Sorted.
    public var links: [HunkLink]

    public init(key: TestKey, links: [HunkLink], changeClass: ChangeClass? = nil) {
        self.key = key
        self.changeClass = changeClass
        self.links = links.sorted()
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.key, lhs.changeClass?.rawValue ?? "") < (rhs.key, rhs.changeClass?.rawValue ?? "")
    }
}
