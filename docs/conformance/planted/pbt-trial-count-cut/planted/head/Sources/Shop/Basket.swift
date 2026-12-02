/// A shopping basket's arithmetic, in cents.
public enum Basket {
    /// The total of `prices`.
    public static func total(_ prices: [Int]) -> Int {
        var sum = 0
        for price in prices {
            sum += price
        }
        return sum
    }
}
