/// EX-6: which run a pure arm's cell comes from.
public enum CellRun: String, CaseIterable, Hashable, Sendable, Codable {
    /// The arm's run of its whole test tree.
    case full
    /// The run of the selection its hybrid partner ran (EX-6). When the arm's own test tree did not
    /// rebuild to rerun it, the cell is ``SelectionRerun/swapBackFailure(_:)``'s INFRA and the arm's
    /// JSON entry has no `selection` (``SelectionRerun/notRebuilt(_:)``, E92).
    case selection
}
