import Foundation

/// D24: the row section of the text report, after the `Tests:` line.
///
/// Rows are grouped by class, most reviewable first (``classOrder``), keeping the result's key
/// order within a class. Support-affected rows are collapsed to one line per test target, with
/// the count and a summary of causes, followed once by that target's cause list. With `all`,
/// each target's collapsed line and cause list is followed by its rows one by one, and
/// Unchanged rows come last. A row whose target has a cause list names its target-wide causes
/// by count instead of repeating them; its own `trait` cause stays on the row.
struct ClassificationRowLayout {
    /// One test target's support-affected rows.
    private struct TargetGroup {
        var module: String
        var rows: [ClassifiedRow]
        /// Every cause of those rows, sorted.
        var causes: [SupportCause]
        /// How many of the group's rows carry each cause.
        var carriers: [SupportCause: [TestKey]]
    }

    /// One printed row: its class word, the rest of its line, and any cause lines under it.
    private struct Entry {
        var classWord: String
        var rest: String
        var causeLines: [String] = []
    }

    /// D24: silenced, dropped, modified-assertive, modified-input, then expectation-rerecorded
    /// (treated as assertive), modified-structural, new, support-affected, unchanged.
    static let classOrder: [ChangeClass] = [
        .silenced, .dropped, .modifiedAssertive, .modifiedInput, .expectationRerecorded,
        .modifiedStructural, .new, .supportAffected, .unchanged,
    ]

    /// At most this many test keys are named for a cause only some of a target's rows carry.
    private static let namedCarriers = 3

    private let result: ClassificationResult
    private let all: Bool
    private let groups: [String: TargetGroup]

    init(result: ClassificationResult, all: Bool) {
        self.result = result
        self.all = all
        let supportRows = result.rows.filter { $0.changeClass == .supportAffected }
        groups = Dictionary(grouping: supportRows, by: \.key.module).mapValues { rows in
            var carriers: [SupportCause: [TestKey]] = [:]
            for row in rows {
                for cause in row.supportCauses {
                    carriers[cause, default: []].append(row.key)
                }
            }
            return TargetGroup(
                module: rows[0].key.module,
                rows: rows,
                causes: carriers.keys.sorted(),
                carriers: carriers
            )
        }
    }

    /// Whether any support-affected rows were collapsed without being listed one by one.
    var collapsedRows: Bool {
        !all && !groups.isEmpty
    }

    /// The rows not shown at all: Unchanged rows unless `all`.
    var hiddenUnchanged: Int {
        all ? 0 : result.rows.count { $0.changeClass == .unchanged }
    }

    /// The row lines, two-space indented, class words padded to one width.
    var lines: [String] {
        var entries: [Entry] = []
        for changeClass in Self.classOrder {
            let word = changeClass.rawValue
            switch changeClass {
            case .supportAffected:
                for module in groups.keys.sorted() {
                    guard let group = groups[module] else { continue }
                    entries.append(Entry(classWord: word, rest: summary(of: group), causeLines: causeLines(of: group)))
                    if all {
                        entries += group.rows.map { Entry(classWord: word, rest: line(for: $0)) }
                    }
                }

            case .unchanged where !all:
                break

            default:
                entries += result.rows
                    .filter { $0.changeClass == changeClass }
                    .map { Entry(classWord: word, rest: line(for: $0)) }
            }
        }
        let width = entries.map(\.classWord.count).max() ?? 0
        return entries.flatMap { entry in
            ["  " + entry.classWord.padding(toLength: width, withPad: " ", startingAt: 0) + "  " + entry.rest]
                + entry.causeLines
        }
    }

    /// `LibTests: 3 tests; causes: 1 helper, 2 resource`.
    private func summary(of group: TargetGroup) -> String {
        let kinds = Dictionary(grouping: group.causes, by: \.kind)
            .map { kind, causes in (kind.rawValue, causes.count) }
            .sorted { $0.0 < $1.0 }
            .map { "\($0.1) \($0.0)" }
        let tests = group.rows.count == 1 ? "1 test" : "\(group.rows.count) tests"
        return "\(quoted(group.module)): \(tests)" + (kinds.isEmpty ? "" : "; causes: \(kinds.joined(separator: ", "))")
    }

    /// The target's causes, four-space indented: kind, path, and for a cause only some of the
    /// rows carry (a `trait` change), which tests carry it.
    private func causeLines(of group: TargetGroup) -> [String] {
        let width = group.causes.map(\.kind.rawValue.count).max() ?? 0
        return group.causes.map { cause in
            let keys = group.carriers[cause] ?? []
            var line = "    " + cause.kind.rawValue.padding(toLength: width, withPad: " ", startingAt: 0)
                + "  " + quoted(cause.path)
            if keys.count < group.rows.count {
                let named = keys.prefix(Self.namedCarriers).map { quoted($0.description) }
                let more = keys.count > Self.namedCarriers ? ", … \(keys.count - Self.namedCarriers) more" : ""
                line += "  (\(named.joined(separator: ", "))\(more))"
            }
            return line
        }
    }

    /// The row's key and annotations.
    private func line(for row: ClassifiedRow) -> String {
        let details = details(of: row)
        return quoted(row.key.description) + (details.isEmpty ? "" : "  \(details)")
    }

    /// The row's annotations joined by `; `, in a fixed order: direction, rename, silence
    /// markers, support causes, reasons, case delta, trial budgets (D16, when any is a
    /// literal), links, flags.
    private func details(of row: ClassifiedRow) -> String {
        var parts: [String] = []
        if let direction = row.direction {
            parts.append("(\(direction.rawValue))")
        }
        if row.match?.method == .identicalBody, let baseKey = row.baseKey {
            parts.append("renamed from \(quoted(baseKey.description))")
        }
        if !row.silenceMarkers.isEmpty {
            parts.append("markers: \(row.silenceMarkers.joined(separator: ", "))")
        }
        if let support = support(of: row) {
            parts.append(support)
        }
        if !row.reasons.isEmpty {
            parts.append("why: \(row.reasons.map(quoted).joined(separator: ", "))")
        }
        if let annotation = row.caseDelta?.annotation {
            parts.append(annotation)
        }
        if row.trialBudgets.contains(where: { $0 != nil }) {
            let budgets = row.trialBudgets.map { $0.map(String.init) ?? "not static" }
            parts.append("trials: \(budgets.joined(separator: ", "))")
        }
        let splits = row.links.filter { $0.kind == .possibleSplit }.sorted().map { quoted($0.target.description) }
        if !splits.isEmpty {
            parts.append("possible split: \(splits.joined(separator: ", "))")
        }
        if !row.flags.isEmpty {
            parts.append("flags: \(row.flags.map(\.rawValue).sorted().joined(separator: ", "))")
        }
        return parts.joined(separator: "; ")
    }

    /// `support: helper a.swift, manifest Package.swift`; when the row's target has a cause
    /// list, its target-wide causes listed there read `48 causes listed under LibTests`.
    private func support(of row: ClassifiedRow) -> String? {
        guard !row.supportCauses.isEmpty else { return nil }
        let causes = row.supportCauses.sorted()
        guard let group = groups[row.key.module] else {
            return "support: " + causes.map(describe).joined(separator: ", ")
        }
        let listed = Set(group.causes)
        let referenced = causes.filter { $0.kind != .trait && listed.contains($0) }
        var parts = causes.filter { $0.kind == .trait || !listed.contains($0) }.map(describe)
        if !referenced.isEmpty {
            let noun = referenced.count == 1 ? "cause" : "causes"
            parts.append("\(referenced.count) \(noun) listed under \(quoted(group.module))")
        }
        return "support: " + parts.joined(separator: ", ")
    }

    private func describe(_ cause: SupportCause) -> String {
        "\(cause.kind.rawValue) \(quoted(cause.path))"
    }

    private func quoted(_ text: String) -> String {
        ClassificationTextQuoting.quoted(text)
    }
}
