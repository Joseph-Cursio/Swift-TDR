/// The changed symbols of one hunk on each side (E44).
public struct HunkSymbols: Hashable, Sendable {
    public var base: [ChangedSymbol]
    public var head: [ChangedSymbol]

    public init(base: [ChangedSymbol] = [], head: [ChangedSymbol] = []) {
        self.base = base
        self.head = head
    }
}
