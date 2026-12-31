public enum Price {
    /// The price in cents rounded to whole units of 100.
    public static func rounded(_ cents: Int) -> Int {
        cents / 100 * 100
    }

    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        let discount = cents * percent / 100
        return cents - discount
    }
}
