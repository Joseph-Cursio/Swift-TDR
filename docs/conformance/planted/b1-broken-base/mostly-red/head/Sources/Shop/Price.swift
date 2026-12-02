public enum Price {
    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }

    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// The sales tax in cents on a price in cents.
    public static func tax(_ cents: Int) -> Int {
        cents * 2 / 10
    }
}
