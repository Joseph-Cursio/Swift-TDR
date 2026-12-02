public enum Price {
    /// The sales tax rate in percent.
    public static func taxRate() -> Int {
        25
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }
}
