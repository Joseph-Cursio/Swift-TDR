public enum Fixtures {
    /// The price in cents the basket test expects for `cents` at 10% off.
    public static func expectedTotal(for cents: Int) -> Int {
        let expected = cents * 9 / 10
        return expected
    }
}
