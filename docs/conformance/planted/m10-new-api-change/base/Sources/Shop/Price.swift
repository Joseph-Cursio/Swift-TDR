public enum Price {
    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// Half of `cents`, rounding a half cent down.
    public static func halved(_ cents: Int) -> Int {
        cents / 2
    }
}
