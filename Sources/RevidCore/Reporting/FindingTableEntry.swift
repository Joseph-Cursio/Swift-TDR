/// One entry of RP-3's table: a row, or an NZ-1 group shown once.
enum FindingTableEntry {
    case row(MatrixRow)
    case group(FindingGroup, first: MatrixRow)

    var lead: MatrixRow {
        switch self {
        case .row(let row): row
        case .group(_, let first): first
        }
    }

    var rowCount: Int {
        switch self {
        case .row: 1
        case .group(let group, _): group.count
        }
    }
}
