import Foundation

/// One of ``BuildCauseClassifier``'s ordered rules: a cause, the evidence lines it reads, and the
/// case-insensitive patterns any of which decides it. A rule that reads diagnostics with no pattern
/// takes every located compiler diagnostic.
public struct BuildCauseRule: Sendable {
    /// Which lines of ``BuildSideEvidence`` a rule reads.
    public enum Lines: Sendable {
        /// TD-Review's disclosure lines only.
        case disclosures
        /// Located diagnostics, unlocated errors, log lines and details.
        case build
    }

    /// The cause the rule decides.
    public var cause: BuildCause
    /// The lines it reads.
    public var lines: Lines
    /// Whether every located diagnostic matches, whatever its text.
    public var everyDiagnostic: Bool
    /// The regular expressions, matched case-insensitively.
    public var patterns: [String]

    /// A rule of the given values.
    public init(cause: BuildCause, lines: Lines, patterns: [String], everyDiagnostic: Bool = false) {
        self.cause = cause
        self.lines = lines
        self.everyDiagnostic = everyDiagnostic
        self.patterns = patterns
    }

    /// The first line of `evidence` this rule matches: located diagnostics, then unlocated errors, log
    /// lines and details, so a located line is the evidence ahead of TD-Review's summary of it. A rule that
    /// takes every diagnostic takes only a located one, never an unlocated error such as "the link
    /// failed".
    public func firstMatch(in evidence: BuildSideEvidence) -> String? {
        switch lines {
        case .disclosures:
            return evidence.disclosures.first(where: matches)

        case .build:
            if everyDiagnostic, let first = evidence.diagnostics.first {
                return first
            }
            return (evidence.diagnostics + evidence.unlocated + evidence.log + evidence.details).first(where: matches)
        }
    }

    /// Whether `line` matches one of the patterns.
    public func matches(_ line: String) -> Bool {
        patterns.contains { line.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }
}
