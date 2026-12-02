public enum Price {
    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }

    /// The sum of the items' prices in cents, as the first release computed it.
    public static func legacyTotal(_ items: [Int]) -> Int {
        var sum = 0
        for item in items {
            sum += item
        }
        return sum
    }
}
