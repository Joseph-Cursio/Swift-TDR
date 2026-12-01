/// CL-8: a Modified-structural row whose old and new versions disagree on the same code is
/// reclassified as assertive (direction `unknown`) and flagged `classifier-contradiction` (E42).
///
/// "The same code" is the old-code pair (R00, R01) or the new-code pair (R10, R11). Only
/// determinate cells count: green or red, and not selection-dependent (EX-6), so a FLAKY or
/// UNCONFIRMED cell never triggers it.
public enum ClassifierContradiction {
    /// `rows` with every contradicted structural row reclassified.
    public static func apply(_ rows: [MatrixRow]) -> [MatrixRow] {
        rows.map { row in
            guard row.changeClass == .modifiedStructural, contradicts(row) else {
                return row
            }
            var reclassified = row
            reclassified.changeClass = .modifiedAssertive
            reclassified.facts.direction = .unknown
            reclassified.facts = reclassified.facts.adding(.classifierContradiction)
            return reclassified
        }
    }

    /// Whether either same-code pair holds two determinate cells that read differently.
    static func contradicts(_ row: MatrixRow) -> Bool {
        [(Arm.r00, Arm.r01), (Arm.r10, Arm.r11)].contains { old, new in
            guard let left = determinate(row, old), let right = determinate(row, new) else {
                return false
            }
            return left != right
        }
    }

    /// The rule symbol of `arm`'s cell when it is green or red and not selection-dependent.
    private static func determinate(_ row: MatrixRow, _ arm: Arm) -> Character? {
        guard let armCell = row.cells.first(where: { $0.arm == arm }), armCell.cell.outcome.isBehavioural else {
            return nil
        }
        if let full = armCell.fullRunCell, full.outcome.ruleSymbol != armCell.cell.outcome.ruleSymbol {
            return nil
        }
        return armCell.cell.outcome.ruleSymbol
    }
}
