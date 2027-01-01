/// How much of the matrix to run (EX-1). Default is Tier 2.
public enum Tier: Int, CaseIterable, Hashable, Sendable, Codable, Comparable {
    /// R00 + R11: what CI already produces.
    case zero = 0
    /// + R01: whether new and modified tests discriminate. The core of TDR.
    case one = 1
    /// + R10: the old spec judging the new code; most suspicious findings live here.
    case two = 2

    public static let `default`: Tier = .two

    public var arms: [Arm] {
        switch self {
        case .zero: [.r00, .r11]
        case .one: [.r00, .r01, .r11]
        case .two: [.r00, .r01, .r10, .r11]
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
