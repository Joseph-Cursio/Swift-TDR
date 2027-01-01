/// Compares one planted variant's answer key with `td-review pr`'s report (E96). Each mismatch is one
/// line; none means the report matches.
enum PlantedCheck {
    static func problems(_ variant: PlantedVariant, _ report: PlantedReport) -> [String] {
        var problems = variant.rows.flatMap { problems($0, report) }
        if let count = variant.rowCount, report.rows.count != count {
            problems.append("\(report.rows.count) rows, expected \(count)")
        }
        for rule in variant.runFires ?? [] where !report.runFired.contains(rule) {
            problems.append("run finding \(rule) missing")
        }
        let everywhere = Set(report.runFired + report.rows.flatMap(\.fired))
        for rule in variant.mustNotFire ?? [] where everywhere.contains(rule) {
            problems.append("\(rule) fired")
        }
        for text in variant.disclosures ?? [] where !report.disclosures.contains(where: { $0.contains(text) }) {
            problems.append("no disclosure containing \"\(text)\"")
        }
        for text in variant.absentDisclosures ?? [] where report.disclosures.contains(where: { $0.contains(text) }) {
            problems.append("a disclosure contains \"\(text)\"")
        }
        for rule in variant.disabled ?? [] where !report.disabled.contains(rule) {
            problems.append("\(rule) not listed as disabled")
        }
        return problems
    }

    /// Splits `problems` by `gap` (E96): the mismatches the gap lists, verbatim, are `expected`;
    /// every other problem is `unexpected`, and so is a listed mismatch that no longer occurs, so a
    /// gap never hides more than it names and goes stale loudly.
    static func triage(_ problems: [String], _ gap: PlantedKnownGap?) -> (unexpected: [String], expected: [String]) {
        let listed = Set(gap?.mismatches ?? [])
        let expected = problems.filter(listed.contains)
        var unexpected = problems.filter { !listed.contains($0) }
        for line in gap?.mismatches ?? [] where !problems.contains(line) {
            unexpected.append("known gap lists \"\(line)\", which no longer occurs; drop it from the key")
        }
        return (unexpected, expected)
    }

    /// `label` against `pattern`: equal, or a prefix when the pattern ends in `*`.
    static func matches(_ label: String, _ pattern: String) -> Bool {
        pattern.hasSuffix("*") ? label.hasPrefix(pattern.dropLast()) : label == pattern
    }

    private static func problems(_ want: PlantedRowExpectation, _ report: PlantedReport) -> [String] {
        guard let row = report.row(want.test) else {
            return ["no row \(want.test)"]
        }
        var problems: [String] = []
        func check(_ field: String, _ got: String?, _ expected: String?) {
            if let expected, got != expected {
                problems.append("\(want.test): \(field) \(got ?? "none"), expected \(expected)")
            }
        }
        check("class", row.changeClass, want.class)
        check("primary", row.primary, want.primary)
        check("level", row.level, want.level)
        check("direction", row.direction, want.direction)
        for (arm, pattern) in (want.cells ?? [:]).sorted(by: { $0.key < $1.key }) {
            let label = row.cells[arm] ?? "<none>"
            if !matches(label, pattern) {
                problems.append("\(want.test): \(arm) \(label), expected \(pattern)")
            }
        }
        for rule in want.fires ?? [] where !row.fired.contains(rule) {
            problems.append("\(want.test): \(rule) did not fire")
        }
        for rule in want.mustNotFire ?? [] where row.fired.contains(rule) {
            problems.append("\(want.test): \(rule) fired")
        }
        for flag in want.flags ?? [] where !row.flags.contains(flag) {
            problems.append("\(want.test): no flag \(flag)")
        }
        for text in want.annotations ?? [] where !row.annotations.contains(where: { $0.contains(text) }) {
            problems.append("\(want.test): no annotation containing \"\(text)\"")
        }
        for text in want.absentAnnotations ?? [] where row.annotations.contains(where: { $0.contains(text) }) {
            problems.append("\(want.test): an annotation contains \"\(text)\"")
        }
        for text in want.whyBenign ?? [] where !row.whyBenign.contains(where: { $0.contains(text) }) {
            problems.append("\(want.test): no why_benign containing \"\(text)\"")
        }
        for text in want.escalation ?? [] where !row.escalations.contains(where: { $0.contains(text) }) {
            problems.append("\(want.test): no escalation containing \"\(text)\"")
        }
        return problems
    }
}
