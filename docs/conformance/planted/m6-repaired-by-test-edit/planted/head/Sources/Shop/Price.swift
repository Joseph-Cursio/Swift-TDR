public enum Price {
    /// The sales tax rate in percent.
    public static func taxRate() -> Int {
        20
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
