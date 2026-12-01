/// A resolved red-kind relation between two arms (U4, U5).
public struct ArmRelation: Hashable, Sendable {
    public var lhs: Arm
    public var rhs: Arm
    public var kind: RedKindRelation

    public init(lhs: Arm, rhs: Arm, kind: RedKindRelation) {
        self.lhs = lhs
        self.rhs = rhs
        self.kind = kind
    }
}
