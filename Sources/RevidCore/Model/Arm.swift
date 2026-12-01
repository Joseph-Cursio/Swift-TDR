/// One side of a comparison.
public enum Revision: String, CaseIterable, Hashable, Sendable, Codable {
    case base
    case head
}

/// One cell column of the run matrix (§6.6): production code × test tree.
public enum Arm: String, CaseIterable, Hashable, Sendable, Codable, Comparable {
    /// Old code, old tests: the baseline.
    case r00 = "R00"
    /// Old code, new tests: can the new spec tell old code from new?
    case r01 = "R01"
    /// New code, old tests: does the new code still meet the old spec?
    case r10 = "R10"
    /// New code, new tests: head.
    case r11 = "R11"

    public var production: Revision {
        switch self {
        case .r00, .r01: .base
        case .r10, .r11: .head
        }
    }

    public var tests: Revision {
        switch self {
        case .r00, .r10: .base
        case .r01, .r11: .head
        }
    }

    /// A hybrid arm mixes one revision's code with the other's tests, and is
    /// built through the profile's `overlay` (EX-3).
    public var isHybrid: Bool { production != tests }

    public init(production: Revision, tests: Revision) {
        switch (production, tests) {
        case (.base, .base): self = .r00
        case (.base, .head): self = .r01
        case (.head, .base): self = .r10
        case (.head, .head): self = .r11
        }
    }

    /// R00, R01, R10, R11: the order of `allCases`.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        let order = allCases
        return (order.firstIndex(of: lhs) ?? 0) < (order.firstIndex(of: rhs) ?? 0)
    }
}
