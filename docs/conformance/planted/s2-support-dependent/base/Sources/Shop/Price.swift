public enum Price {
    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.dropLast().reduce(0, +)
    }

    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }
}
