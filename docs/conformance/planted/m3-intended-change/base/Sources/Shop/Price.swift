public enum Price {
    /// Half of `cents`, rounding a half cent down.
    public static func halved(_ cents: Int) -> Int {
        cents / 2
    }
}
