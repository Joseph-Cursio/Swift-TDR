/// CF-2, E128: the warnings that name the tests a pull request puts on the known-flaky list or takes off it, with what
/// each did in this run: one that passes on both codes gives no sign of being flaky.
public enum KnownFlakyChangeRenderer {
    /// At most this many tests are named in each warning a person reads; the JSON names every one.
    static let cap = 10
    /// The longest name such a warning prints.
    static let nameLimit = 200

    /// How much a warning says.
    enum Length {
        case whole
        /// ``cap`` names. `rest` says where the others are, if anywhere.
        case short(rest: String)
    }

    /// One listed name. `note` is what stands behind it in brackets.
    private struct Entry {
        var name: String
        var note: String?
        var isTest = true
    }

    /// Which way tests go, and what follows once the pull request is merged.
    private enum Direction {
        case added, removed

        func start(_ tests: String) -> String {
            switch self {
            case .added:
                "the PR puts \(tests) on the known-flaky list, so once it is merged a regression there is only a "
                    + "note (CF-2)"

            case .removed:
                "the PR takes \(tests) off the known-flaky list, so once it is merged a change there is a finding "
                    + "again (CF-2)"
            }
        }
    }

    private static let inJSON = Length.short(rest: " (listed in --format json)")

    /// For a run that judged `rows`, whole, as the JSON has them.
    static func warnings(_ change: KnownFlakyChange, rows: [MatrixRow]) -> [String] {
        lines(change, rows: rows, length: .whole)
    }

    /// For `td-review classify`, which runs no test but knows them; `isShort` in the terminal.
    public static func warnings(
        _ change: KnownFlakyChange, classified rows: [ClassifiedRow], isShort: Bool
    ) -> [String] {
        let kept = change.leavingOutRenames(rows.map { ($0.baseKey, $0.headKey) })
        let entry = { (name: String, named: [ClassifiedRow]?) in
            guard let named else {
                return Entry(name: name, note: noSuchTest, isTest: false)
            }
            return Entry(name: name, note: named.allSatisfy { $0.changeClass == .dropped } ? deleted : nil)
        }
        let byName = Dictionary(grouping: rows) { $0.key.description }
        let byOldName = Dictionary(grouping: rows) { ($0.baseKey ?? $0.key).description }
        let length = isShort ? inJSON : .whole
        return [
            line(kept.added.map { entry($0, byName[$0]) }, of: .added, length: length),
            line(kept.removed.map { entry($0, byOldName[$0]) }, of: .removed, length: length),
        ].compactMap(\.self)
    }

    /// For `td-review config`, which reads no test, so a renamed one is named by both names.
    public static func warnings(_ change: KnownFlakyChange) -> [String] {
        [
            line(change.added.map { Entry(name: $0) }, of: .added, length: .short(rest: "")),
            line(change.removed.map { Entry(name: $0) }, of: .removed, length: .short(rest: "")),
        ].compactMap(\.self)
    }

    /// The report's `warnings` as the text and the comment print them, the long ones shortened.
    static func shown(_ warnings: [String], of report: MatrixReport) -> [String] {
        guard let change = report.knownFlakyChange else {
            return warnings
        }
        let short = zip(
            lines(change, rows: report.rows, length: .whole), lines(change, rows: report.rows, length: inJSON)
        )
        let shortened = Dictionary(short) { first, _ in first }
        return warnings.map { shortened[$0] ?? $0 }
    }

    /// Not that there is none: an XCTest method inherited from another module runs, and has no row.
    private static let noSuchTest = "TD-Review finds no such test"
    private static let deleted = "deleted by the PR"

    private static func lines(_ change: KnownFlakyChange, rows: [MatrixRow], length: Length) -> [String] {
        let kept = change.leavingOutRenames(rows.map { ($0.baseKey, $0.headKey) })
        guard !kept.isEmpty else {
            return []
        }
        // The list can have thousands of names, so each is looked up, not searched for.
        let byName = Dictionary(grouping: rows) { $0.key.description }
        let byOldName = Dictionary(grouping: rows) { ($0.baseKey ?? $0.key).description }
        let added = kept.added.map { entry($0, rows: byName[$0] ?? []) }
        let removed = kept.removed.map { entry($0, rows: byOldName[$0] ?? []) }
        let results = "; here, old code → new code"
        return [
            line(added, of: .added, length: length, intro: results),
            line(removed, of: .removed, length: length, intro: results),
        ].compactMap(\.self)
    }

    /// `nil` when there are no `entries`. Names that no test has come last, so that they can't push a test out of a
    /// shortened line.
    private static func line(
        _ entries: [Entry], of direction: Direction, length: Length, intro: String = ""
    ) -> String? {
        guard !entries.isEmpty else {
            return nil
        }
        let sorted = entries.filter(\.isTest) + entries.filter { !$0.isTest }
        var shown = sorted[...]
        var more = ""
        if case .short(let rest) = length {
            shown = sorted.prefix(cap).map { entry in
                Entry(name: entry.name.shortened(to: nameLimit), note: entry.note)
            }[...]
            more = sorted.count > cap ? " +\(sorted.count - cap) more\(rest)" : ""
        }
        return direction.start(entries.count == 1 ? "1 test" : "\(entries.count) tests") + intro + ": "
            + shown.map { quoted($0.name) + ($0.note.map { " (\($0))" } ?? "") }.joined(separator: ", ") + more
    }

    /// The name as D22 quotes it, and also in quotes when it holds what this list puts around names. Otherwise one name
    /// could read as several, or as a test with a result.
    private static func quoted(_ name: String) -> String {
        let quoted = ClassificationTextQuoting.quoted(name)
        let needsQuotes = name.unicodeScalars.contains { scalar in
            scalar.properties.isWhitespace || scalar == "," || scalar == "→"
        }
        return needsQuotes && quoted == name ? "\"\(name)\"" : quoted
    }

    /// `PASS → PASS`: the test on the old code and on the new, in the version the new code comes with. A test that the
    /// pull request drops or silences has its old version's results. Tests that share a name each have theirs.
    private static func entry(_ name: String, rows: [MatrixRow]) -> Entry {
        guard !rows.isEmpty else {
            return Entry(name: name, note: noSuchTest, isTest: false)
        }
        return Entry(name: name, note: rows.map(result).joined(separator: "; "))
    }

    private static func result(_ row: MatrixRow) -> String {
        let arms: [Arm] = switch row.changeClass {
        case .new: [.r01, .r11]
        case .dropped, .silenced: [.r00, .r10]
        default: [.r00, .r11]
        }
        let labels = arms.map { FindingTableRenderer.cellLabel(row, $0) }
        return labels.joined(separator: " → ") + (row.changeClass == .dropped ? ", \(deleted)" : "")
    }
}

public extension MatrixReport {
    /// What reading the configuration says to whoever reads the report: its warnings, and the tests the pull request
    /// puts on the known-flaky list or takes off it (E128), before the run's own warnings.
    mutating func add(_ loaded: ConfigLoader.Loaded) {
        knownFlakyChange = loaded.knownFlakyChange
        warnings = loaded.warnings + KnownFlakyChangeRenderer.warnings(loaded.knownFlakyChange, rows: rows) + warnings
    }
}
