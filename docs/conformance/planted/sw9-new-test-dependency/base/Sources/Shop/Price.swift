import Pricing

public enum Price {
    /// The sum of the items' prices in cents, rounded to the nearest five cents.
    public static func total(_ items: [Int]) -> Int {
        Rounding.nearestFive(items.reduce(0, +))
    }
}
