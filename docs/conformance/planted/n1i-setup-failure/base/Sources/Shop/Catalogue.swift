public enum Catalogue {
    static let prices: [String: Int] = ["pear": 100]

    /// The price in cents of `item`, or nil when the catalogue does not list it.
    public static func price(of item: String) -> Int? {
        prices[item]
    }
}
