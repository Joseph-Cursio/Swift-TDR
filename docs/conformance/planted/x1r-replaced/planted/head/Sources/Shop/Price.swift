public enum Price {
    /// The price in cents, rounded half up to whole units of 100 cents.
    public static func rounded(_ cents: Int) -> Int {
        (cents + 50) / 100 * 100
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }
}
