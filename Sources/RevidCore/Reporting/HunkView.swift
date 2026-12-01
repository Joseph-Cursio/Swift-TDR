/// WL-4 (E51): each production hunk with the test rows linked to it and their findings. M1 shows
/// matrix evidence only; TK-7 adds the other instruments' lines from M2.
enum HunkView {
    /// Lines shown under one hunk before `+n more` (illustrative, like NZ-2's cap).
    static let rowCap = 10

    /// The hunks shown, in order, and how many NZ-2's cap hid. `all` shows every hunk and every
    /// linked row, ungrouped and uncapped.
    static func entries(_ report: MatrixReport, all: Bool) -> (entries: [HunkViewEntry], hidden: Int) {
        guard let linkage = report.linkage, linkage.state == .built else {
            return ([], 0)
        }
        let linked = links(report.rows)
        var entries = linkage.hunks.map { hunk in
            entry(hunk, linked: linked[hunk.id] ?? [], all: all)
        }
        entries.sort(by: precedes)
        guard !all, entries.count > FindingTableRenderer.cap else {
            return (entries, 0)
        }
        return (Array(entries.prefix(FindingTableRenderer.cap)), entries.count - FindingTableRenderer.cap)
    }

    /// By the most severe linked level (unlinked hunks last), then by hunk (TK-7's order).
    static func precedes(_ lhs: HunkViewEntry, _ rhs: HunkViewEntry) -> Bool {
        switch (lhs.level, rhs.level) {
        case let (left?, right?) where left != right: left < right
        case (.some, nil): true
        case (nil, .some): false
        default: lhs.hunk.id < rhs.hunk.id
        }
    }

    /// Each hunk's linked rows and how they link: WL-1's `[static]` and `[stack]` links, and the
    /// hunks X3's diagnostics name (`[diagnostic]`).
    static func links(_ rows: [MatrixRow]) -> [HunkID: [(row: MatrixRow, methods: Set<String>)]] {
        var linked: [HunkID: [(row: MatrixRow, methods: Set<String>)]] = [:]
        for row in rows {
            guard let verdict = row.verdict else {
                continue
            }
            var methods: [HunkID: Set<String>] = [:]
            for link in verdict.links {
                methods[link.hunk, default: []].insert(link.via.rawValue)
            }
            for case .diagnosticHunk(let id) in verdict.findings.flatMap(\.whereToLook) {
                methods[id, default: []].insert("diagnostic")
            }
            for (id, via) in methods {
                linked[id, default: []].append((row, via))
            }
        }
        return linked
    }

    static func entry(
        _ hunk: ProductionHunk, linked: [(row: MatrixRow, methods: Set<String>)], all: Bool
    ) -> HunkViewEntry {
        let ordered = linked.sorted { FindingTableRenderer.precedes($0.row, $1.row) }
        let shown = ordered.filter { all || !FindingTableRenderer.collapses($0.row) }
        var rows: [HunkViewRow] = []
        var groupIndex: [String: Int] = [:]
        for (row, methods) in shown {
            if !all, let group = row.verdict?.group {
                if let index = groupIndex[group] {
                    rows[index].count += 1
                    rows[index].methods = Array(Set(rows[index].methods).union(methods)).sorted()
                    continue
                }
                groupIndex[group] = rows.count
            }
            rows.append(HunkViewRow(lead: row, count: 1, methods: methods.sorted()))
        }
        let hidden = all ? 0 : rows.dropFirst(rowCap).reduce(0) { $0 + $1.count }
        return HunkViewEntry(
            hunk: hunk,
            level: linked.compactMap { $0.row.verdict?.level }.min(),
            rows: all ? rows : Array(rows.prefix(rowCap)),
            collapsed: linked.count - shown.count,
            hidden: hidden
        )
    }
}
