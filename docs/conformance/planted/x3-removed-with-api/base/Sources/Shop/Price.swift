public enum Price {
    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// The sum of the items' prices in cents, the original spelling.
    public static func legacyTotal(_ items: [Int]) -> Int {
        var sum = 0
        for item in items {
            sum += item
        }
        return sum
    }
}
