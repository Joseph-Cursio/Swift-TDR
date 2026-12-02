public enum Price {
    /// The exchange rate from euros to dollars, in hundredths.
    public static func rate() -> Int {
        108
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(into: 0) { $0 += $1 }
    }
}
