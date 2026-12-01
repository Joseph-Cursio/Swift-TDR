/// FI-10's membership pairs per class, and EX-6's partner of each hybrid arm.
public enum ComparisonPairs {
    /// The pairs of `changeClass` whose two arms are both in `tier`: Unchanged R00/R11;
    /// Support-affected, Dropped and Silenced R00/R10 (the code effect, §6.6); New R01/R11; a
    /// Modified (or expectation-rerecorded) row R00/R10 and R01/R11, counted once.
    public static func pairs(for changeClass: ChangeClass, tier: Tier) -> [ArmPair] {
        let candidates: [ArmPair] = switch changeClass {
        case .unchanged:
            [ArmPair(old: .r00, new: .r11)]

        case .supportAffected, .dropped, .silenced:
            [ArmPair(old: .r00, new: .r10)]

        case .new:
            [ArmPair(old: .r01, new: .r11)]

        case .modifiedStructural, .modifiedAssertive, .modifiedInput, .expectationRerecorded:
            [ArmPair(old: .r00, new: .r10), ArmPair(old: .r01, new: .r11)]
        }
        return candidates.filter { tier.arms.contains($0.old) && tier.arms.contains($0.new) }
    }

    /// EX-6: the pure arm a hybrid's cells are compared with, run on the same selection:
    /// R01 with R11 (both use the head test tree), R10 with R00 (the base test tree).
    public static func partner(of hybrid: Arm) -> Arm? {
        switch hybrid {
        case .r01: .r11
        case .r10: .r00
        case .r00, .r11: nil
        }
    }
}
