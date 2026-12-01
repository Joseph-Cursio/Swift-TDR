/// EX-6: which run a pure arm's cell comes from.
public enum CellRun: String, CaseIterable, Hashable, Sendable, Codable {
    /// The arm's run of its whole test tree.
    case full
    /// The run of the selection its hybrid partner ran.
    case selection
}
