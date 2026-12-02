public enum Price {
    /// The price in cents after a discount of `percent` percent; a negative discount counts as none.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * max(percent, 0) / 100
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }
}
