import Foundation

/// The part of `td-review pr --format json`'s document (RP-5, `PRReportDocument`) buildability reads:
/// the arms, the header's disclosure lines, the headline's broken base and head, the rows' cells for
/// repair evidence, and the timing block kept verbatim. Unknown fields are ignored, so a later
/// schema minor version still reads.
struct TDReviewReport: Decodable, Hashable, Sendable {
    var schemaVersion: String?
    var header: TDReviewReportHeader
    var headline: TDReviewReportHeadline?
    var rows: [TDReviewRow]?
    var timing: JSONValue?

    /// The report in `data`.
    static func read(_ data: Data) throws -> Self {
        try CorpusCoding.decode(Self.self, from: data)
    }

    /// The arm named `name`.
    func arm(_ name: String) -> TDReviewArmEntry? {
        header.arms.first { $0.arm == name }
    }

    /// The header's disclosure lines.
    var disclosures: [String] {
        header.disclosures ?? []
    }

    /// The compiler diagnostics in the DNC cells of `arm`, in row order, without repeats.
    func repairDiagnostics(_ arm: String) -> [String] {
        var seen: Set<String> = []
        var lines: [String] = []
        for row in rows ?? [] {
            guard let cell = row.cells[arm], cell.label.hasPrefix("DNC") else {
                continue
            }
            for detail in (cell.issues ?? []).flatMap({ $0.details ?? [] }) where seen.insert(detail).inserted {
                lines.append(detail)
            }
        }
        return lines
    }
}
