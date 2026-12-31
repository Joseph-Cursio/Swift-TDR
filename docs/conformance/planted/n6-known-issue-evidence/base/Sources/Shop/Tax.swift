public enum Tax {
    /// The tax in cents refunded on a purchase of `cents` cents, at 20%.
    public static func refund(_ cents: Int) -> Int {
        cents / 10
    }

    /// The price in cents including 20% tax.
    public static func gross(_ cents: Int) -> Int {
        cents + cents / 5
    }
}
