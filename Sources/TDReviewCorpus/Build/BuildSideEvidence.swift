import Foundation

/// What TD-Review's report says about one side's build: TD-Review's own disclosure lines for the side, the
/// compiler diagnostics TD-Review located, its unlocated build errors, the status details and the build
/// log's lines. ``BuildCauseRule`` reads located diagnostics, then unlocated errors, the log and the
/// details.
public struct BuildSideEvidence: Hashable, Sendable {
    /// The header's disclosure lines about this side (EX-10's cutoff lines among them).
    public var disclosures: [String]
    /// Compiler errors TD-Review located: the arm's `build_diagnostics` that carry a location, or a
    /// repaired side's DNC details.
    public var diagnostics: [String]
    /// The arm's `build_diagnostics` without a location, as messages: SwiftPM and clang `error:`
    /// lines, and TD-Review's "the link failed".
    public var unlocated: [String]
    /// The arm's status detail, E100's head line, failed-target reasons.
    public var details: [String]
    /// The bounded build log (E93), one entry per line.
    public var log: [String]

    /// Evidence of the given lines.
    public init(
        disclosures: [String] = [],
        diagnostics: [String] = [],
        unlocated: [String] = [],
        details: [String] = [],
        log: [String] = []
    ) {
        self.disclosures = disclosures
        self.diagnostics = diagnostics
        self.unlocated = unlocated
        self.details = details
        self.log = log
    }

    /// `text` split into lines, without escape sequences, surrounding blanks, empty lines or the
    /// bounded log's truncation marker.
    public static func lines(_ text: String?) -> [String] {
        guard let text else {
            return []
        }
        return EvidenceScrubber.withoutEscapes(text)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "[log truncated]" }
    }
}
