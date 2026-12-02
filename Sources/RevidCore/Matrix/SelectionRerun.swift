/// EX-6, E92: what a pure arm did with its hybrid partner's selection, read from the arm's own result.
/// It is the one reading behind the header's partner clause (the profile's hybrid disclosure), the
/// provenance's arm detail line, the Markdown comment that reuses the provenance, and the JSON arm
/// entry's `selection`, so they agree in every case: the selection ran; the arm's own tree did not
/// rebuild when written back; the arm did not run its own tests; the hybrid was skipped (E88) or
/// ran an empty selection.
public enum SelectionRerun: Hashable, Sendable {
    /// No selection was recorded: the arm is a hybrid (its selection is its own run), its hybrid was
    /// skipped or ran nothing, or the arm did not run its own tests, so the pipeline reran nothing.
    case noSelection
    /// The selection was recorded, but the arm's own test tree did not rebuild when written back:
    /// no selection test ran and every selection cell reads ``swapBackFailure(_:)``.
    case notRebuilt(SelectionSummary)
    /// The arm ran the selection. EX-10's later fingerprint check may still mark the arm INFRA; it
    /// ran the selection all the same.
    case ran(SelectionSummary)

    /// E92: a pure arm with a recorded selection ran it unless every selection cell is the
    /// swap-back failure the pipeline writes when the arm's tree did not rebuild.
    public init(_ result: ArmResult) {
        guard !result.arm.isHybrid, let selection = result.selection else {
            self = .noSelection
            return
        }
        let failure = Self.swapBackFailure(result.arm)
        let failed = !result.selectionTests.isEmpty
            && result.selectionTests.allSatisfy { $0.cell?.outcome == failure }
        self = failed ? .notRebuilt(selection) : .ran(selection)
    }

    /// EX-6: the cell of each selection test when `partner`'s own tree could not be written back and
    /// rebuilt.
    public static func swapBackFailure(_ partner: Arm) -> Outcome {
        .infra(raw: "the \(partner.rawValue) workspace did not rebuild as before")
    }

    /// The selection the arm ran, `nil` unless ``ran(_:)``.
    public var ranSelection: SelectionSummary? {
        if case .ran(let selection) = self {
            return selection
        }
        return nil
    }
}
