public enum Price {
    /// The price in cents after a discount of `percent` percent, rounding the discount half up.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - (cents * percent + 50) / 100
    }
}
