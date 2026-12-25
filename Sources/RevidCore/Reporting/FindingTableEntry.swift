/// One entry of RP-3's table: a row, or an NZ-1 group shown once.
enum FindingTableEntry {
    case row(MatrixRow)
    /// `helperFiles` are the changed helpers' files of every member (E106), sorted.
    case group(FindingGroup, first: MatrixRow, helperFiles: [String])

    /// At most this many changed helpers' files are named in one cell.
    static let helperFileCap = 3

    var lead: MatrixRow {
        switch self {
        case .row(let row): row
        case .group(_, let first, _): first
        }
    }

    var rowCount: Int {
        switch self {
        case .row: 1
        case .group(let group, _, _): group.count
        }
    }

    /// WL-1: the places the table names, in order, and how many more there are: the changed helpers' files
    /// (of every member of a group, since each may have its own), then the first other place.
    var places: (shown: [WhereToLook], more: Int) {
        let all = lead.verdict?.primaryFinding.whereToLook ?? []
        var files = all.filter(\.isHelperFile)
        if case .group(_, _, let helperFiles) = self {
            files = helperFiles.map { .helperFile($0) }
        }
        let others = all.filter { !$0.isHelperFile }
        let shown = Array(files.prefix(Self.helperFileCap) + others.prefix(1))
        return (shown, files.count + others.count - shown.count)
    }
}
