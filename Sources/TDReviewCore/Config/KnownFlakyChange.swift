/// CF-2, E128: the tests a pull request puts on the known-flaky list or takes off it. Its own list applies only once it
/// is merged (E57), so while it is open is the time to object.
public struct KnownFlakyChange: Hashable, Sendable, Codable {
    /// Sorted, each once.
    public var added: [String]
    public var removed: [String]
    /// The base's list, by which a renamed test is known to be listed already.
    public var listed: [String]

    public var isEmpty: Bool { added.isEmpty && removed.isEmpty }

    public init(added: [String] = [], removed: [String] = [], listed: [String] = []) {
        self.added = added
        self.removed = removed
        self.listed = listed
    }

    /// What merging the pull request does to `base`'s list: its own edits, from `fork`, the commit it branched off, to
    /// `head`, that `base` doesn't have already.
    init(fork: [String], base: [String], head: [String]) {
        added = Set(head).subtracting(fork).subtracting(base).sorted()
        removed = Set(fork).subtracting(head).intersection(base).sorted()
        listed = base
    }

    /// The change without the tests that the pull request only renames or moves: `keys` has each test's name at base
    /// and at head. A test that is listed by its old name is on the list already (E60), so its new name adds nothing.
    /// And one whose new name is on the list after the change isn't taken off with its old name.
    func leavingOutRenames(_ keys: [(base: TestKey?, head: TestKey?)]) -> Self {
        let known = Set(listed + removed)
        let after = Set(listed).subtracting(removed).union(added)
        var copy = self
        for key in keys {
            guard let base = key.base?.description, let head = key.head?.description, base != head,
                  known.contains(base), after.contains(head) else {
                continue
            }
            copy.removed.removeAll { $0 == base }
            copy.added.removeAll { $0 == head }
        }
        return copy
    }
}
