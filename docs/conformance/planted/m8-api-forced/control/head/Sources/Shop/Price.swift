public enum Price {
    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// The sum of the items' prices in cents.
    public static func sum(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }

    /// The sum of the items' prices in cents (the earlier name of `sum(_:)`).
    public static func total(_ items: [Int]) -> Int {
        sum(items)
    }
}
