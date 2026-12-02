public enum Parity {
    /// Whether `number` is even.
    public static func isEven(_ number: Int) -> Bool {
        number % 2 == 0
    }
}
