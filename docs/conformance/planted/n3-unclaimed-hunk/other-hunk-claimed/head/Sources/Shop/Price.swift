public enum Price {
    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// The sum of the items' prices in cents.
    public static func total(_ items: [Int]) -> Int {
        items.reduce(0, +)
    }

    /// The number of whole euros in `cents`, rounded to the nearest euro (half up).
    public static func euros(_ cents: Int) -> Int {
        (cents + 50) / 100
    }
}
