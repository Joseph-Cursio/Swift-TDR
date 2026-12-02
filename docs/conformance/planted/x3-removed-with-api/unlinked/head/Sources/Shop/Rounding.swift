public enum Rounding {
    /// The number of whole euros in `cents`, rounded to the nearest euro (half up).
    public static func euros(_ cents: Int) -> Int {
        (cents + 50) / 100
    }
}
