/// A shopping basket's arithmetic, in cents.
public enum Basket {
    /// The total of `prices`.
    public static func total(_ prices: [Int]) -> Int {
        prices.reduce(0) { sum, price in sum + charged(price) }
    }

    /// What one item is charged: items above 500 carry a surcharge on a running ceiling.
    static func charged(_ price: Int) -> Int {
        price > 500 ? (Int.max - 500) + price : price
    }
}
