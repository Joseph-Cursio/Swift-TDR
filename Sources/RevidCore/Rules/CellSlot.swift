/// A class-relative cell a rule names (E35). ``ClassReads`` resolves it to arms per class.
public enum CellSlot: Hashable, Sendable {
    /// The class's single old-code / new-code pair: R00→R11 (Unchanged), R00→R10
    /// (Support-affected U-rules, Dropped, Silenced), R01→R11 (New).
    case old, new
    /// Modified rows: the old version on old and new code (R00, R10), the new version (R01, R11).
    case oldVersionOld, oldVersionNew, newVersionOld, newVersionNew
    /// A concrete arm (S-rules).
    case arm(Arm)
    /// Each new-code cell the class reads, one alternative per cell (U7).
    case newCode
    /// Each cell the class reads, one alternative per cell (H1).
    case anyRead

    /// Whether the slot expands to one alternative per arm.
    public var isExistential: Bool {
        self == .newCode || self == .anyRead
    }
}
