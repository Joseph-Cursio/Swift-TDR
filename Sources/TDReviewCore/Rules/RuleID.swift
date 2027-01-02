/// The natural-order key of a rule ID.
private struct SortKey: Comparable {
    var prefix: String
    var number: Int
    var suffix: String

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.prefix, lhs.number, lhs.suffix) < (rhs.prefix, rhs.number, rhs.suffix)
    }
}

/// Every rule of the §7.7 table, plus the reserved ``gate`` finding (E34, E37) and CF-2's
/// ``knownFlaky`` note (E60).
///
/// `Comparable` is FI-1's "lowest rule ID": natural order by letter prefix, then number, then
/// suffix (`""` < `"a"` < `"b"` < `"i"` < `"r"` < `"s"`), with ``gate`` last.
public enum RuleID: String, CaseIterable, Hashable, Sendable, Codable, Comparable {
    case b01 = "B1"
    case c1a = "C1a", c1b = "C1b", c02 = "C2", c03 = "C3", c04 = "C4", c05 = "C5"
    case cr1 = "CR1"
    case h01 = "H1"
    case m01 = "M1", m02 = "M2", m2s = "M2s", m03 = "M3", m04 = "M4", m05 = "M5", m06 = "M6", m07 = "M7"
    case m08 = "M8", m09 = "M9", m10 = "M10", m11 = "M11"
    case n01 = "N1", n1i = "N1i", n02 = "N2", n03 = "N3", n04 = "N4", n05 = "N5", n06 = "N6", n07 = "N7"
    case s01 = "S1", s02 = "S2", s03 = "S3", s04 = "S4", s05 = "S5", s06 = "S6"
    case u01 = "U1", u02 = "U2", u03 = "U3", u04 = "U4", u05 = "U5", u06 = "U6", u07 = "U7", u08 = "U8", u09 = "U9"
    case u10 = "U10"
    case x01 = "X1", x1r = "X1r", x02 = "X2", x03 = "X3", x04 = "X4", x05 = "X5", x06 = "X6"
    case z01 = "Z1"
    /// §6.7's `Indeterminate(reason)` as a finding. Not a §7.7 rule; sorts after every rule.
    case gate
    /// CF-2's note on a listed test whose outcome changed (E60). Not a §7.7 rule; sorts last.
    case knownFlaky = "known-flaky"

    /// B1, H1 and the gate finding: findings that say a row cannot be compared (E37).
    public var isGateType: Bool {
        [.b01, .h01, .gate].contains(self)
    }

    /// The rules of §7.7's tables: every case except ``gate`` and ``knownFlaky``.
    public static var tableRules: [Self] {
        allCases.filter { ![.gate, .knownFlaky].contains($0) }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.sortKey < rhs.sortKey
    }

    private var sortKey: SortKey {
        guard self != .gate else {
            return SortKey(prefix: "~", number: 0, suffix: "")
        }
        guard self != .knownFlaky else {
            return SortKey(prefix: "~", number: 1, suffix: "")
        }
        let text = rawValue
        let prefix = String(text.prefix { $0.isLetter && $0.isUppercase })
        let rest = text.dropFirst(prefix.count)
        let digits = String(rest.prefix(while: \.isNumber))
        let suffix = String(rest.dropFirst(digits.count))
        return SortKey(prefix: prefix, number: Int(digits) ?? 0, suffix: suffix)
    }
}
