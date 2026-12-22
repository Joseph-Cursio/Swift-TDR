/// The hunks one test row links to (WL-1).
public struct RowHunkLinks: Hashable, Sendable, Codable, Comparable {
    /// Which row: rows can share a key (E119).
    public var row: RowIdentity
    /// The row's class: a D2 collision leaves a Dropped and a New row with the same key, and
    /// each keeps its own links. `nil` matches any class.
    public var changeClass: ChangeClass?
    /// Sorted.
    public var links: [HunkLink]

    public var key: TestKey { row.key }

    public init(row: RowIdentity, links: [HunkLink], changeClass: ChangeClass? = nil) {
        self.row = row
        self.changeClass = changeClass
        self.links = links.sorted()
    }

    /// The links of `key`'s only row.
    public init(key: TestKey, links: [HunkLink], changeClass: ChangeClass? = nil) {
        self.init(row: RowIdentity(key: key), links: links, changeClass: changeClass)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.key, lhs.changeClass?.rawValue ?? "", lhs.row) < (rhs.key, rhs.changeClass?.rawValue ?? "", rhs.row)
    }
}
