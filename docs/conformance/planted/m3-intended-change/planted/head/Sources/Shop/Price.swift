public enum Price {
    /// Half of `cents`, rounding a half cent up.
    public static func halved(_ cents: Int) -> Int {
        (cents + 1) / 2
    }
}
