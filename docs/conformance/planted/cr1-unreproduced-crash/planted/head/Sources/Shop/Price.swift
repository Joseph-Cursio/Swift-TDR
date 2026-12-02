public enum Price {
    /// The sum of the items' prices in cents, ignoring negative entries.
    public static func total(_ items: [Int]) -> Int {
        items.filter { $0 >= 0 }.reduce(0, +)
    }
}
