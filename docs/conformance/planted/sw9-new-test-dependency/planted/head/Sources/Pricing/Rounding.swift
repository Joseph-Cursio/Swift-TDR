public enum Rounding {
    /// `cents` rounded to the nearest multiple of five.
    public static func nearestFive(_ cents: Int) -> Int {
        (cents + 4) / 5 * 5
    }
}
