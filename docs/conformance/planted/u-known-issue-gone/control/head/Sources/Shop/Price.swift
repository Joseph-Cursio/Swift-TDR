public enum Price {
    /// The price in cents rounded to whole units of 100.
    public static func rounded(_ cents: Int) -> Int {
        cents / 100 * 100
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        var sum = 0
        for item in items {
            sum += item
        }
        return sum
    }
}
