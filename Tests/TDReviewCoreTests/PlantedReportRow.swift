/// One row of `td-review pr --format json` as the planted harness reads it (E96).
struct PlantedReportRow: CustomStringConvertible {
    /// `Module/Suite/name()`, as the answer key names rows.
    var test: String
    var changeClass: String
    var primary: String?
    var level: String?
    /// Arm → cell label.
    var cells: [String: String]
    /// Every rule among the row's findings, sorted.
    var fired: [String]
    var flags: [String]
    /// The assertion direction from the row facts (CL-3), or `none`.
    var direction: String
    /// The verdict's annotations and every finding's, in report order.
    var annotations: [String]
    /// Every finding's `why_benign`, in report order.
    var whyBenign: [String]
    /// Every finding's escalation text (WL-1's raises), in report order.
    var escalations: [String]

    init(_ row: [String: Any]) {
        let id = row["id"] as? [String: Any] ?? [:]
        let module = id["module"] as? String ?? ""
        let suites = id["suite_path"] as? [String] ?? []
        test = ([module] + suites + [id["name"] as? String ?? ""]).joined(separator: "/")
        changeClass = row["class"] as? String ?? ""
        let verdict = row["verdict"] as? [String: Any] ?? [:]
        primary = verdict["primary"] as? String
        level = verdict["level"] as? String
        let rawCells = row["cells"] as? [String: [String: Any]] ?? [:]
        cells = rawCells.compactMapValues { $0["label"] as? String }
        let findings = verdict["findings"] as? [[String: Any]] ?? []
        fired = Set(findings.compactMap { $0["rule"] as? String }).sorted()
        let facts = row["facts"] as? [String: Any] ?? [:]
        flags = facts["flags"] as? [String] ?? []
        direction = facts["direction"] as? String ?? "none"
        annotations = (verdict["annotations"] as? [String] ?? [])
            + findings.flatMap { $0["annotations"] as? [String] ?? [] }
        whyBenign = findings.compactMap { $0["why_benign"] as? String }
        escalations = findings.compactMap { $0["escalation"] as? String }
    }

    var description: String {
        let cellText = cells.keys.sorted().map { "\($0)=\(cells[$0] ?? "")" }.joined(separator: " ")
        return "\(test): \(changeClass) | \(primary ?? "-") \(level ?? "-") | \(cellText) | fired "
            + fired.joined(separator: ",")
    }
}
