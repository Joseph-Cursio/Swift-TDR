import Foundation
@testable import TDReviewCore

/// NFR-1, E94: a report with its timing block taken out, so two runs of the same commits compare
/// byte for byte on everything else. Every test that compares runs goes through this and says so.
enum TimingStrip {
    /// The text report up to the blank line before ``TimingRenderer/heading``, or before the total that stands alone.
    static func text(_ report: String) -> String {
        let short = report.range(of: "\n\n" + TimingRenderer.shortHeading)
        guard let range = report.range(of: "\n\n" + TimingRenderer.heading + "\n") ?? short else {
            return report
        }
        return String(report[..<range.lowerBound]) + "\n"
    }

    /// The Markdown comment without its last block, the timing `<details>`.
    static func markdown(_ comment: String) -> String {
        guard let range = comment.range(of: "\n\n<details><summary>Timing</summary>\n") else {
            return comment
        }
        return String(comment[..<range.lowerBound]) + "\n"
    }

    /// The JSON document without its top-level `timing` object.
    static func json(_ data: Data) throws -> JSONNode {
        guard case .object(var members) = try JSONDecoder().decode(JSONNode.self, from: data) else {
            return try JSONDecoder().decode(JSONNode.self, from: data)
        }
        members["timing"] = nil
        return .object(members)
    }
}
