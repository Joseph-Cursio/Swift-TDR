/// How a half cent is rounded.
public enum Rounding {
    case down
    case up
}

public enum Price {
    /// The price in cents after a discount of `percent` percent.
    public static func discounted(_ cents: Int, percent: Int) -> Int {
        cents - cents * percent / 100
    }

    /// Half of `cents`, rounding a half cent up.
    public static func halved(_ cents: Int) -> Int {
        halved(cents, mode: .up)
    }

    /// Half of `cents`, rounding a half cent as `mode` says.
    public static func halved(_ cents: Int, mode: Rounding) -> Int {
        switch mode {
        case .down: cents / 2
        case .up: (cents + 1) / 2
        }
    }
}
