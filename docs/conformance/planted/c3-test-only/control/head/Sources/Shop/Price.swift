public enum Price {
    /// The price in cents after a discount of `percent` percent, never below zero.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        max(0, cents - cents * percent / 100)
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }
}
