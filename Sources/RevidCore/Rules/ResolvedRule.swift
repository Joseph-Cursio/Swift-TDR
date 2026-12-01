/// A rule resolved for one class: its spec and its concrete alternatives (E35).
public struct ResolvedRule: Hashable, Sendable {
    public var spec: RuleSpec
    public var alternatives: [ResolvedAlternative]
    /// The arm of NZ-1's decisive cell for this class, when the rule has one.
    public var groupArm: Arm?

    public init(spec: RuleSpec, alternatives: [ResolvedAlternative], groupArm: Arm?) {
        self.spec = spec
        self.alternatives = alternatives
        self.groupArm = groupArm
    }

    public var id: RuleID { spec.id }

    /// Resolves `spec` for `changeClass`; existential slots expand to one alternative per arm.
    public static func resolve(_ spec: RuleSpec, for changeClass: ChangeClass) -> Self {
        let expanded = spec.pattern.alternatives.flatMap { alternative in
            expand(alternative, rule: spec, changeClass: changeClass)
        }
        let decisiveArm = spec.groupSlot.flatMap { ClassReads.arms($0, for: changeClass).first }
        return Self(spec: spec, alternatives: expanded, groupArm: decisiveArm)
    }

    private static func expand(
        _ alternative: PatternAlternative, rule: RuleSpec, changeClass: ChangeClass
    ) -> [ResolvedAlternative] {
        let requires = Array(Set(alternative.requires + rule.requires)).sorted()
        let existential = alternative.cells.first(where: \.slot.isExistential)
        let choices: [Arm?] = existential.map { ClassReads.arms($0.slot, for: changeClass).map(Optional.some) } ?? [nil]
        return choices.compactMap { chosen in
            var constraints: [ArmConstraint] = []
            for cell in alternative.cells {
                let arms = cell.slot.isExistential
                    ? chosen.map { [$0] } ?? []
                    : ClassReads.arms(cell.slot, for: changeClass)
                guard let arm = arms.first else {
                    return nil
                }
                constraints.append(ArmConstraint(arm: arm, predicate: cell.predicate))
            }
            var relations: [ArmRelation] = []
            for relation in alternative.relations {
                guard let lhs = ClassReads.arms(relation.lhs, for: changeClass).first,
                      let rhs = ClassReads.arms(relation.rhs, for: changeClass).first else {
                    return nil
                }
                relations.append(ArmRelation(lhs: lhs, rhs: rhs, kind: relation.kind))
            }
            return ResolvedAlternative(constraints: constraints, relations: relations, requires: requires)
        }
    }
}
