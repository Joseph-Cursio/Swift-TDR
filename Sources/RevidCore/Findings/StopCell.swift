/// A cell that stopped a rule (§6.7), with the text the gate finding prints.
public struct StopCell: Hashable, Sendable, Codable, Comparable {
    public var arm: Arm
    public var text: String
    /// HARNESS-INCOMPATIBLE or INFRA: H1 reports these, not the gate finding (E38).
    public var isHarness: Bool
    /// NZ-1's reason kind.
    public var kind: String

    public init(arm: Arm, text: String, isHarness: Bool, kind: String) {
        self.arm = arm
        self.text = text
        self.isHarness = isHarness
        self.kind = kind
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.arm, lhs.text) < (rhs.arm, rhs.text)
    }
}
