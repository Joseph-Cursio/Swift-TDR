extension MatrixRenderer {
    /// NO-2 evidence of the shown rows' cells that have issues, each with its values (E152).
    static func evidenceLines(_ rows: [MatrixRow]) -> [String] {
        rows.flatMap { row in
            row.cells.flatMap { armCell in
                armCell.cell.issues.prefix(3).flatMap { issue in
                    let place = issue.location.map { " (\($0.description))" } ?? ""
                    let line = "  \(row.key.description) \(armCell.arm.rawValue) \(armCell.cell.outcome.label): "
                        + "\(IssueDetailLines.message(issue))\(place)"
                    return [line] + detailLines(issue, of: armCell.cell).map { "    \($0)" }
                }
            }
        }
    }

    /// What stands below an issue's message: the compiler's messages, or what the check gave (E152). The details of a
    /// production build that failed name only the compiler's warning group.
    static func detailLines(_ issue: IssueEvidence, of cell: CellResult) -> [String] {
        switch cell.outcome {
        case .dncUnit, .dncCollateral: compilerLines(issue, of: cell)
        case .dncTarget: []
        default: IssueDetailLines.lines(issue)
        }
    }

    /// E145: the compiler's messages behind a cell that did not compile, each `path:line: message`: the first three,
    /// and how many more there are.
    static func compilerLines(_ issue: IssueEvidence, of cell: CellResult) -> [String] {
        guard [.dncUnit, .dncCollateral].contains(cell.outcome) else {
            return []
        }
        let more = issue.details.count - 3
        return Array(issue.details.prefix(3)) + (more > 0 ? ["and \(more) more"] : [])
    }
}
