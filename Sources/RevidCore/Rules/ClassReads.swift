/// Which cells each class reads (§7.7 "Which cells each class reads", E35), and how a rule's
/// class-relative slots resolve to arms.
public enum ClassReads {
    /// The arms a class reads, in arm order.
    public static func readSet(_ changeClass: ChangeClass) -> [Arm] {
        switch changeClass {
        case .unchanged: [.r00, .r11]
        case .new: [.r01, .r11]
        case .dropped, .silenced: [.r00, .r10]

        case .supportAffected, .modifiedStructural, .modifiedAssertive, .modifiedInput, .expectationRerecorded:
            Arm.allCases
        }
    }

    /// The new-code cells a class reads (U7), in arm order.
    public static func newCode(_ changeClass: ChangeClass) -> [Arm] {
        readSet(changeClass).filter { $0.production == .head }
    }

    /// The arms `slot` names for `changeClass`; empty when the slot does not apply to it.
    public static func arms(_ slot: CellSlot, for changeClass: ChangeClass) -> [Arm] {
        let modified = changeClass.isModified || changeClass == .expectationRerecorded
        switch slot {
        case .old:
            return modified ? [] : [changeClass == .new ? .r01 : .r00]

        case .new:
            guard !modified else {
                return []
            }
            return [[.unchanged, .new].contains(changeClass) ? .r11 : .r10]

        case .oldVersionOld:
            return modified ? [.r00] : []

        case .oldVersionNew:
            return modified ? [.r10] : []

        case .newVersionOld:
            return modified ? [.r01] : []

        case .newVersionNew:
            return modified ? [.r11] : []

        case .arm(let arm):
            return readSet(changeClass).contains(arm) ? [arm] : []

        case .newCode:
            return newCode(changeClass)

        case .anyRead:
            return readSet(changeClass)
        }
    }
}
