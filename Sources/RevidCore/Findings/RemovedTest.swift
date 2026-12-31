/// E129: a test that the pull request deletes or silences, as the headline names it, whatever its finding or level.
public struct RemovedTest: Hashable, Sendable, Codable {
    public var key: TestKey
    /// Deleted; silenced otherwise.
    public var isDeleted: Bool
    /// `X2 Redundant removal`, or `Indeterminate`. The reason for that can hold repository text, so the table has it.
    public var finding: String

    /// Every dropped or silenced test of `rows`, in the table's order (RP-3): the most serious first.
    static func list(_ rows: [MatrixRow]) -> [Self] {
        rows.filter { [.dropped, .silenced].contains($0.changeClass) }
            .sorted(by: FindingTableRenderer.precedes)
            .compactMap { row in
                row.verdict.map { verdict in
                    let primary = verdict.primaryFinding
                    return Self(
                        key: row.key, isDeleted: row.changeClass == .dropped,
                        finding: primary.rule.isGateType ? "Indeterminate" : primary.label
                    )
                }
            }
    }
}
