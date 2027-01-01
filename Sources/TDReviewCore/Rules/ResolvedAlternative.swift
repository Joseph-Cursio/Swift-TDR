/// One alternative of a rule resolved for a class: concrete arms only (E35).
public struct ResolvedAlternative: Hashable, Sendable {
    public var constraints: [ArmConstraint]
    public var relations: [ArmRelation]
    /// The rule's and the alternative's requirements, sorted.
    public var requires: [Requirement]

    public init(constraints: [ArmConstraint], relations: [ArmRelation], requires: [Requirement]) {
        self.constraints = constraints
        self.relations = relations
        self.requires = requires
    }

    /// The arms the alternative reads, in arm order.
    public var arms: [Arm] {
        Array(Set(constraints.map(\.arm))).sorted()
    }
}
