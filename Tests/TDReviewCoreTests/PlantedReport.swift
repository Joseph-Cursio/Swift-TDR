import Foundation

/// What the planted harness reads from `td-review pr --format json` (RP-5's document, E96): the rows,
/// the run findings, the header's disclosures and its disabled rules.
struct PlantedReport {
    var rows: [PlantedReportRow]
    /// Rules of the run-level findings, sorted.
    var runFired: [String]
    var disclosures: [String]
    var disabled: Set<String>

    init(_ json: String) throws {
        guard let document = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            throw PlantedReportError.notAnObject
        }
        rows = (document["rows"] as? [[String: Any]] ?? []).map(PlantedReportRow.init)
        let runFindings = document["run_findings"] as? [[String: Any]] ?? []
        runFired = Set(runFindings.compactMap { $0["rule"] as? String }).sorted()
        let header = document["header"] as? [String: Any] ?? [:]
        disclosures = header["disclosures"] as? [String] ?? []
        let disabledEntries = header["disabled_rules"] as? [[String: Any]] ?? []
        disabled = Set(disabledEntries.flatMap { $0["rules"] as? [String] ?? [] })
    }

    /// The row the answer key names `test`.
    func row(_ test: String) -> PlantedReportRow? {
        rows.first { $0.test == test }
    }

    /// The rows and run findings, one line each, for a failure message.
    var summary: String {
        (rows.map(\.description) + ["run findings: " + runFired.joined(separator: ",")]).joined(separator: "\n")
    }
}
