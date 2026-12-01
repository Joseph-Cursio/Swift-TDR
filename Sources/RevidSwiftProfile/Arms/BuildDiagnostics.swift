import Foundation
import RevidCore

/// NO-2: a failed build's evidence. The log's tail is mostly a frontend command line, so the
/// diagnostics are read from the whole log.
enum BuildDiagnostics {
    /// How many diagnostics a failed build keeps.
    static let limit = 10
    /// SwiftPM's closing line, which says nothing a diagnostic does not.
    static let summary = "Build failed"
    /// SwiftPM's line for a compiler job that failed, followed by its whole command line.
    static let failedJob = "failed with a nonzero exit code"

    /// An OSC 8 terminal hyperlink marker, ended by ST or BEL.
    static let hyperlink = "\u{1B}\\]8;;[^\u{1B}\u{07}]*(\u{1B}\\\\|\u{07})"

    /// `text` without ANSI colour sequences and terminal hyperlinks.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            .replacingOccurrences(of: hyperlink, with: "", options: .regularExpression)
    }

    /// The distinct `file:line:column: error: …` lines, then location-less `error: …` lines
    /// (a manifest that cannot be read, say), at most ``limit``.
    static func errors(in text: String, paths: PackagePaths) -> [IssueEvidence] {
        var seen: Set<String> = []
        var located: [IssueEvidence] = []
        var bare: [IssueEvidence] = []
        for line in text.split(separator: "\n").map(String.init) {
            guard let range = line.range(of: "error: ") else {
                continue
            }
            let message = paths.scrub(String(line[range.upperBound...]))
            let prefix = String(line[..<range.lowerBound])
            guard message != summary, !message.contains(failedJob), seen.insert(prefix + message).inserted else {
                continue
            }
            if let location = location(prefix, paths: paths) {
                located.append(IssueEvidence(location: location, message: message))
            } else if prefix.trimmingCharacters(in: .whitespaces).isEmpty {
                bare.append(IssueEvidence(location: nil, message: message))
            }
        }
        return Array((located + bare).prefix(limit))
    }

    /// `path:line:column: ` → its location, relative to the package root when under it.
    private static func location(_ prefix: String, paths: PackagePaths) -> IssueLocation? {
        let parts = prefix.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 4, let line = Int(parts[parts.count - 3]), let column = Int(parts[parts.count - 2]) else {
            return nil
        }
        let path = parts.dropLast(3).joined(separator: ":")
        return IssueLocation(path: paths.relative(path) ?? path, line: line, column: column)
    }
}
