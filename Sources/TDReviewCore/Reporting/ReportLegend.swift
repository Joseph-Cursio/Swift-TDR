import Foundation

/// E136: what the labels in a report mean, for a reader who has nothing but the report. Only what this report uses is
/// explained, so the legend stays short.
enum ReportLegend {
    /// One line of the legend: labels of one kind, with their meanings.
    struct Topic: Hashable {
        var name: String
        var items: [Item]
    }

    struct Item: Hashable {
        var label: String
        var meaning: String
    }

    static let heading = "How to read it:"
    /// The width at which the terminal's lines break, between two items.
    static let width = 100

    /// The terminal's block; empty when the report has nothing to explain.
    static func lines(_ report: MatrixReport, all: Bool) -> [String] {
        let topics = topics(report, entries: FindingTableRenderer.shown(report, all: all).entries)
        return topics.isEmpty ? [] : [heading] + topics.flatMap(wrapped)
    }

    /// `entries` are those the report shows.
    static func topics(_ report: MatrixReport, entries: [FindingTableEntry]) -> [Topic] {
        guard let findings = report.findings else {
            return []
        }
        let topics = [
            Topic(name: "columns", items: entries.isEmpty ? [] : columns),
            Topic(name: "results", items: results(entries)),
            Topic(name: "levels", items: levels(report, findings: findings, entries: entries)),
            Topic(name: "tests", items: classes(entries)),
            Topic(name: "words", items: words(findings, entries: entries)),
        ]
        return topics.filter { !$0.items.isEmpty }
    }

    private static let columns = [
        Item(label: "R00", meaning: "old code, old tests"),
        Item(label: "R01", meaning: "old code, new tests"),
        Item(label: "R10", meaning: "new code, old tests"),
        Item(label: "R11", meaning: "new code, new tests"),
    ]

    /// Every result the shown entries have, but for PASS, in the order they first appear.
    private static func results(_ entries: [FindingTableEntry]) -> [Item] {
        let cells = entries.flatMap(\.lead.cells)
        let outcomes = cells.flatMap { [$0.cell.outcome] + ($0.fullRunCell.map { [$0.outcome] } ?? []) }
        var items: [Item] = []
        for item in outcomes.compactMap(result) where !items.contains(item) {
            items.append(item)
        }
        return items
    }

    /// The meaning of each label of the table, but for PASS, which says it itself, and the two that have a detail.
    private static let meanings = [
        "XPASS": "its known issue didn't happen",
        "FAIL@A": "a check in the test itself failed",
        "FAIL(setup)": "failed while the test was being set up",
        "FAIL(outside)": "failed outside the test's own body, as in a helper",
        "ERROR": "threw an error that it didn't catch",
        "CRASH": "crashed",
        "TIMEOUT": "stopped, as it took too long",
        "SKIPPED": "skipped or disabled, so nothing was checked",
        "XFAIL": "passed, and its known issue happened",
        "DNC": "doesn't compile there",
        "DNC(collateral)": "not built, as other code in its file doesn't compile",
        "DNC(target)": "its test target doesn't build",
        "NOT-RUN": "gave no result",
        "UNATTRIBUTED": "something failed, and it isn't known in which test",
        "CANCELLED": "cancelled before it ended",
        "INFRA": "the run went wrong, which says nothing about the test",
        "UNCONFIRMED": "a changed result that wasn't confirmed",
        "—": "the test doesn't exist there",
        "·": "not run: not needed, or the finding says why",
    ]

    /// `nil` for PASS.
    static func result(_ outcome: Outcome) -> Item? {
        switch outcome {
        case let .flaky(failures, runs):
            return Item(label: outcome.label, meaning: "failed in \(failures) of \(runs) runs")

        case .harnessIncompatible:
            // The reason is the row's own.
            return Item(label: "HARNESS-INCOMPATIBLE", meaning: "these tests can't be put together with that code")

        default:
            let label = FindingTableRenderer.tableLabel(outcome)
            return meanings[label].map { Item(label: label, meaning: $0) }
        }
    }

    private static func levels(
        _ report: MatrixReport, findings: FindingsReport, entries: [FindingTableEntry]
    ) -> [Item] {
        let word = VerdictLevel.neutral.rawValue
        let saysNeutral = findings.otherNeutral > 0 || entries.contains { $0.lead.verdict?.level == .neutral }
            || HunkViewRenderer.lines(report, all: false).contains { $0.contains(" \(word) ") }
        let levels = findings.levelCounts.map(\.level).filter { $0 != .neutral } + (saysNeutral ? [.neutral] : [])
        return levels.sorted().map { Item(label: $0.rawValue, meaning: meaning($0)) }
    }

    static func meaning(_ level: VerdictLevel) -> String {
        switch level {
        case .mostSuspicious: "a check that would fail now was removed or hidden"
        case .suspicious: "the change or its tests may be wrong"
        case .verify: "right only if the new behaviour is intended"
        case .note: "worth a glance"
        case .indeterminate: "can't be compared, for the reason given"
        case .uninformative: "fits the change, but can't tell new code from old"
        case .expected: "evidence for the change"
        case .neutral: "nothing to report"
        }
    }

    private static func classes(_ entries: [FindingTableEntry]) -> [Item] {
        let used = Set(entries.map(\.lead.changeClass))
        return ChangeClass.allCases.filter(used.contains).compactMap { changeClass in
            meaning(changeClass).map { Item(label: changeClass.rawValue, meaning: $0) }
        }
    }

    /// `nil` for the classes that say it themselves.
    static func meaning(_ changeClass: ChangeClass) -> String? {
        switch changeClass {
        case .unchanged, .new: nil
        case .supportAffected: "the same test, but its traits, or a helper, import or file it may use, changed"
        case .modifiedStructural: "edited, and still checks the same"
        case .modifiedAssertive: "what it checks was edited"
        case .modifiedInput: "the values it tries were edited"
        case .expectationRerecorded: "the saved result it compares with changed"
        case .dropped: "deleted"
        case .silenced: "disabled or skipped, or its failures are expected now"
        }
    }

    private static func words(_ findings: FindingsReport, entries: [FindingTableEntry]) -> [Item] {
        var items: [Item] = []
        let headline = HeadlineRenderer.lines(findings, baseBroken: nil)
        if headline.contains(where: { $0.contains("discriminat") }) {
            items.append(Item(label: "discriminates", meaning: "a check in the test tells the old code from the new"))
        }
        if findings.held > 0 {
            items.append(Item(label: "held", meaning: "not edited, and passes on the old code and on the new"))
        }
        if entries.contains(where: { FindingTableRenderer.repeats($0.lead) != nil }) {
            items.append(Item(label: "runs agree", meaning: "each of them passed, or each failed, in whatever way"))
        }
        items += links(entries)
        let rules = entries.compactMap { $0.lead.verdict?.primaryFinding.rule }
        if let rule = rules.first(where: { !$0.isGateType && $0 != .knownFlaky }) {
            items.append(
                Item(label: "\(rule.rawValue) and the like", meaning: "TD-Review's rules, listed by td-review rules")
            )
        }
        return items
    }

    /// The tags of the places to look, each once.
    private static func links(_ entries: [FindingTableEntry]) -> [Item] {
        var items: [Item] = []
        for place in entries.flatMap(\.places.shown) {
            let item: Item? = switch place {
            case .hunk(_, .static):
                Item(label: "[static]", meaning: "linked by the names in the source, which can link too much")

            case .diagnosticHunk:
                Item(label: "[diagnostic]", meaning: "named by the compiler's errors")

            case .supportFile:
                Item(label: "[support]", meaning: "a changed helper, import or data file that the test may use")

            case .helperFile:
                Item(label: "[helper]", meaning: "has a changed helper that the test calls")

            default: nil
            }
            if let item, !items.contains(item) {
                items.append(item)
            }
        }
        return items
    }

    /// The topic in lines of at most ``width`` characters, unless one item is longer.
    private static func wrapped(_ topic: Topic) -> [String] {
        let indent = "  " + String(repeating: " ", count: "columns: ".count)
        var lines: [String] = []
        var line = "  " + (topic.name + ":").padding(toLength: "columns: ".count, withPad: " ", startingAt: 0)
        for (index, item) in topic.items.enumerated() {
            let text = "\(item.label) = \(item.meaning)" + (index == topic.items.count - 1 ? "" : ";")
            if index > 0, line.count + 1 + text.count > width {
                lines.append(line)
                line = indent + text
            } else {
                line += (index == 0 ? "" : " ") + text
            }
        }
        return lines + [line]
    }
}
