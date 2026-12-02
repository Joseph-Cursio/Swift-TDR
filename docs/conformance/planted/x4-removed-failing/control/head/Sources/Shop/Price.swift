public enum Price {
    /// The sales tax rate applied at checkout.
    public static let taxRate = 0.25

    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(into: 0) { $0 += $1 }
    }
}
