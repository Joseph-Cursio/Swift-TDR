/// One entry of RP-3's table: a row, or an NZ-1 group shown once.
enum FindingTableEntry {
    case row(MatrixRow)
    case group(FindingGroup, first: MatrixRow, shared: Shared)

    /// What a group's line says for all its members.
    struct Shared {
        /// The changed helpers' files of every member (E106), sorted.
        var helperFiles: [String]
        /// Those that every member has (E140).
        var remarks: [FindingRemark]
        /// Every member, in the table's order.
        var rows: [MatrixRow]

        init(_ rows: [MatrixRow]) {
            self.rows = rows
            let findings = rows.compactMap(\.verdict?.primaryFinding)
            helperFiles = Set(findings.flatMap(\.whereToLook).compactMap(\.helperFile)).sorted()
            remarks = (findings.first?.remarks ?? []).filter { remark in
                findings.allSatisfy { $0.remarks.contains(remark) }
            }
        }
    }

    /// At most this many changed helpers' or support files are named in one cell.
    static let helperFileCap = 3

    /// At most this many edited tests of a group are described (E143).
    static let editedRowCap = 3

    /// The rows whose edits the report describes, if they were edited.
    var editedRows: [MatrixRow] {
        switch self {
        case .row(let row): [row]
        case .group(_, _, let shared): shared.rows
        }
    }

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
    /// (of every member of a group, since each may have its own) or, for an S-rule, whose finding is about them, the
    /// support files (E125; NZ-1 groups S rows by those files, so the lead's are the group's), then the first other
    /// place.
    var places: (shown: [WhereToLook], more: Int) {
        let all = lead.verdict?.primaryFinding.whereToLook ?? []
        var files = all.filter(\.isHelperFile)
        if case .group(_, _, let shared) = self {
            files = shared.helperFiles.map { .helperFile($0) }
        }
        let isAboutSupport = SupportRules.specs.contains { $0.id == lead.verdict?.primary }
        if isAboutSupport {
            files += all.filter(\.isSupportFile)
        }
        let others = all.filter { !$0.isHelperFile && !(isAboutSupport && $0.isSupportFile) }
        let shown = Array(files.prefix(Self.helperFileCap) + others.prefix(1))
        return (shown, files.count + others.count - shown.count)
    }
}
