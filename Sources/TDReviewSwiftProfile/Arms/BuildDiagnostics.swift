import Foundation
import TDReviewCore

/// NO-2: a failed build's evidence, read from the whole log by ``SwiftBuildLogParser``: the
/// log's tail is mostly a frontend command line.
enum BuildDiagnostics {
    /// How many diagnostics a failed build keeps.
    static let limit = 10
    /// An OSC 8 terminal hyperlink marker, ended by ST or BEL.
    static let hyperlink = "\u{1B}\\]8;;[^\u{1B}\u{07}]*(\u{1B}\\\\|\u{07})"

    /// `text` without ANSI colour sequences and terminal hyperlinks.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            .replacingOccurrences(of: hyperlink, with: "", options: .regularExpression)
    }

    /// The located errors, then location-less ones, then a link failure, at most ``limit``. E100: the
    /// `deciding` error, the one outside the repair scope that names the failure, comes first, so
    /// TDReviewCore's head line reads entry 0 without knowing which error decided it.
    static func errors(in text: String, paths: PackagePaths, deciding: BuildError? = nil) -> [IssueEvidence] {
        let reading = SwiftBuildLogParser.read(text, paths: paths)
        var errors = reading.errors
        if let deciding {
            errors.removeAll { $0 == deciding }
            errors.insert(deciding, at: 0)
        }
        let located = errors.map { error in
            IssueEvidence(
                location: IssueLocation(path: error.path, line: error.line, column: error.column),
                message: error.message,
                details: error.group.map { ["[#\($0)]"] } ?? []
            )
        }
        let bare = reading.unlocated.map { IssueEvidence(location: nil, message: $0) }
        let link = reading.hasLinkError ? [IssueEvidence(location: nil, message: "the link failed")] : []
        return Array((located + bare + link).prefix(limit))
    }
}
