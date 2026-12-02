import Shop

public enum Fixtures {
    /// The price in cents the basket test expects for `cents` at 10% off.
    public static func expectedTotal(for cents: Int) -> Int {
        let expected = Price.discounted(cents, percent: 10)
        return expected
    }
}
