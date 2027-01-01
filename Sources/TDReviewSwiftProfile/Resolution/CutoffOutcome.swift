import TDReviewCore

/// EX-10, SW-9: what the resolution cutoff did in one production revision's workspace.
struct CutoffOutcome: Hashable, Sendable {
    let cutoff: ResolutionCutoff
    /// The source-control pins the workspace resolved, sorted by identity (NFR-1).
    var pins: [ResolvedPin] = []
    /// Identities still pinned to a version dated after the cutoff, sorted.
    var unmet: [String] = []
    /// Why `swift package resolve` failed, when it did: the build then resolves on its own.
    var failure: String?

    /// EX-10: whether the cutoff was applied. A failed resolve leaves the build to resolve on its
    /// own, so the revision's arms record no cutoff and the header never says it resolved under one.
    var applied: Bool {
        failure == nil
    }

    /// The day to stamp on the revision's arms (RP-5's `resolution_cutoff`): `nil` when the cutoff
    /// was not applied (EX-10).
    var appliedDay: String? {
        applied ? cutoff.day : nil
    }

    /// RP-1's header lines for `revision`: the cutoff (EX-10's acceptance wording), then the
    /// pins it gave, then what it could not meet. A failed resolve gives one line instead, without
    /// the "resolved: cutoff" wording.
    func disclosures(revision: Revision) -> [String] {
        let name = revision.rawValue
        if let failure {
            let line = "\(name) has no Package.resolved; cutoff \(cutoff.day) not applied: \(failure), so the build "
                + "resolved dependencies itself (EX-10)"
            return [line]
        }
        var lines = ["\(name) resolved: cutoff \(cutoff.day) (no Package.resolved)"]
        if !pins.isEmpty {
            lines.append("\(name) pins under the cutoff: \(pins.map(\.displayText).joined(separator: ", ")) (EX-10)")
        }
        if !unmet.isEmpty {
            lines.append("\(name): cutoff \(cutoff.day) could not be met for \(unmet.joined(separator: ", ")): "
                + "no version tagged by then satisfied the manifests within "
                + "\(CutoffResolution.maxRounds) rounds, so they keep the version SwiftPM chose (EX-10)")
        }
        return lines
    }
}
