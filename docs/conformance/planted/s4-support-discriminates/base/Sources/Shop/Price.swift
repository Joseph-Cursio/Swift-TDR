public enum Price {
    /// The price in cents after a discount of `percent` percent, rounding the discount down.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }
}
