public enum Price {
    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }

    /// The sum of the items' prices in cents, as the first release computed it.
    @available(*, deprecated, renamed: "total(_:)")
    public static func legacyTotal(_ items: [Int]) -> Int {
        total(items)
    }
}
