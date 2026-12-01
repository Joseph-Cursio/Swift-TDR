/// A resolved cell constraint: an arm and its predicate.
public struct ArmConstraint: Hashable, Sendable {
    public var arm: Arm
    public var predicate: CellPredicate

    public init(arm: Arm, predicate: CellPredicate) {
        self.arm = arm
        self.predicate = predicate
    }
}
