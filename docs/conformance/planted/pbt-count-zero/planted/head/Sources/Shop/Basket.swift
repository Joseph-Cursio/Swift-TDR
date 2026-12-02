/// A shopping basket's arithmetic, in cents.
public enum Basket {
    /// The total of `prices`: two or more items go at half price.
    public static func total(_ prices: [Int]) -> Int {
        let sum = prices.reduce(0, +)
        return prices.count > 1 ? sum / 2 : sum
    }
}
