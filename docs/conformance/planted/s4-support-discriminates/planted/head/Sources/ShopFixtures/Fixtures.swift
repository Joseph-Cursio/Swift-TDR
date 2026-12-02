public enum Fixtures {
    /// The prices in cents the basket test accepts for `cents` at 10% off: nine tenths, rounded half up.
    public static func acceptableTotals(for cents: Int) -> ClosedRange<Int> {
        let nineTenths = (cents * 9 + 5) / 10
        return nineTenths...nineTenths
    }
}
