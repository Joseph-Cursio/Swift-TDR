public enum Fixtures {
    /// The prices in cents the basket test accepts for `cents` at 10% off: within a cent of nine tenths.
    public static func acceptableTotals(for cents: Int) -> ClosedRange<Int> {
        let nineTenths = cents * 9 / 10
        return (nineTenths - 1)...(nineTenths + 1)
    }
}
