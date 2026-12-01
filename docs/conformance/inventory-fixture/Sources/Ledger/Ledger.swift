public struct Ledger {
    public var entries: [Int] = []

    public init() {}

    public var total: Int { entries.reduce(0, +) }
}
