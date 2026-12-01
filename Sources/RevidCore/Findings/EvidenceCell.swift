/// A cell a finding rests on (FI-6): the arm and its outcome label.
public struct EvidenceCell: Hashable, Sendable, Codable, Comparable {
    public var arm: Arm
    public var outcome: String

    public init(arm: Arm, outcome: String) {
        self.arm = arm
        self.outcome = outcome
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.arm < rhs.arm
    }
}
