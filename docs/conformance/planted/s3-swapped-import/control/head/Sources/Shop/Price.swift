public enum Price {
    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        let discount = cents * percent / 100
        return cents - discount - discount
    }
}
