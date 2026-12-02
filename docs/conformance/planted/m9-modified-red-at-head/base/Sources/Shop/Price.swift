public enum Price {
    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }
}
