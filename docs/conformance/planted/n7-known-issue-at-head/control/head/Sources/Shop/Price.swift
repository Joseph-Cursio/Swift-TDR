public enum Price {
    /// The discount in cents on `cents` cents, at `percent` percent.
    public static func discount(_ cents: Int, percent: Int) -> Int {
        let hundredths = cents * percent
        return hundredths / 100
    }

    /// The price in cents including 20% tax.
    public static func gross(_ cents: Int) -> Int {
        cents + cents / 5
    }
}
