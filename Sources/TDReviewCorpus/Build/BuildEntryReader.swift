import Foundation

/// Reads one `td-review pr --tier 0` run into a ``BuildEntry`` (pure): a TD-Review killed by a signal is
/// `tool-error` with no exit code (its termination status is the signal number, never an RP-8 code);
/// exit 2 is `tool-error` with standard error's deciding line as evidence, exit 3 is `infra` (RP-8);
/// otherwise R00's and R11's statuses decide the status and ``BuildCauseClassifier`` each side's cause.
enum BuildEntryReader {
    /// The base build's arm.
    static let baseArm = "R00"
    /// The head build's arm.
    static let headArm = "R11"

    /// The entry for the pull request `id` built with the resolution cutoff `cutoff`.
    static func entry(id: String, cutoff: String, result: TDReviewRunResult) -> BuildEntry {
        let stderrLine = decidingLine(result.stderr).map(EvidenceScrubber.scrub)
        if let signal = result.signal {
            var entry = BuildEntry(id: id, status: .toolError, exitCode: nil, cutoff: cutoff)
            let line = EvidenceScrubber.scrub(
                "TD-Review was killed by signal \(signal)" + (stderrLine.map { ": " + $0 } ?? "")
            )
            entry.evidenceBase = line
            entry.evidenceHead = line
            return entry
        }
        var entry = BuildEntry(id: id, status: .toolError, exitCode: Int(result.exitCode), cutoff: cutoff)
        guard result.exitCode != 2 else {
            entry.evidenceBase = stderrLine
            entry.evidenceHead = stderrLine
            return entry
        }
        let report: TDReviewReport
        do {
            report = try TDReviewReport.read(result.stdout)
        } catch {
            entry.status = result.exitCode == 3 ? .infra : .toolError
            let fallback = "TD-Review exited \(result.exitCode) and its JSON report did not read"
            entry.evidenceBase = stderrLine ?? fallback
            entry.evidenceHead = stderrLine ?? fallback
            return entry
        }
        entry.resolutionDisclosures = resolutionDisclosures(report.disclosures)
        guard result.exitCode == 0 || result.exitCode == 3 else {
            let line = stderrLine ?? "TD-Review exited \(result.exitCode)"
            entry.evidenceBase = line
            entry.evidenceHead = line
            return entry
        }
        read(report, exitCode: result.exitCode, into: &entry)
        return entry
    }

    /// The first `error:` line, else the first line that is not a `warning:`: `td-review pr` warns on
    /// standard error before it builds anything (NFR-9, E116).
    static func decidingLine(_ stderr: String) -> String? {
        let lines = BuildSideEvidence.lines(stderr)
        return lines.first { $0.lowercased().hasPrefix("error:") }
            ?? lines.first { !$0.lowercased().hasPrefix("warning:") }
    }

    /// The status and per-side causes from a report that read.
    private static func read(_ report: TDReviewReport, exitCode: Int32, into entry: inout BuildEntry) {
        let base = report.arm(baseArm)
        let head = report.arm(headArm)
        entry.repairedFilesBase = base?.repair?.excludedFiles
        entry.repairedFilesHead = head?.repair?.excludedFiles
        if exitCode == 3 || base?.status == "infra" || head?.status == "infra" {
            entry.status = .infra
            entry.evidenceBase = base?.status == "infra" ? base?.statusDetail.map(EvidenceScrubber.scrub) : nil
            entry.evidenceHead = head?.status == "infra" ? head?.statusDetail.map(EvidenceScrubber.scrub) : nil
            return
        }
        guard let base, let head, ["ran", "build-failed"].contains(base.status),
              ["ran", "build-failed"].contains(head.status) else {
            entry.status = .toolError
            entry.evidenceBase = unexpected(baseArm, base)
            entry.evidenceHead = unexpected(headArm, head)
            return
        }
        let baseFailed = base.status == "build-failed"
        let headFailed = head.status == "build-failed"
        switch (baseFailed, headFailed) {
        case (true, true):
            entry.status = .bothBroken

        case (true, false):
            entry.status = .baseBroken

        case (false, true):
            entry.status = .headBroken

        case (false, false):
            let repaired = (base.repair?.repaired ?? false) || (head.repair?.repaired ?? false)
            entry.status = repaired ? .buildsWithRepair : .builds
        }
        let baseReading = reading(base, side: "base", report: report, headline: nil)
        let headReading = reading(head, side: "head", report: report, headline: report.headline?.headBroken)
        entry.causeBase = baseReading?.cause
        entry.evidenceBase = baseReading?.evidence
        entry.causeHead = headReading?.cause
        entry.evidenceHead = headReading?.evidence
    }

    /// One side's cause: classified when it did not build or repair changed it, otherwise only
    /// E81's unmet or unapplied cutoff.
    private static func reading(
        _ arm: TDReviewArmEntry, side: String, report: TDReviewReport, headline: String?
    ) -> BuildCauseReading? {
        let disclosures = sideDisclosures(report.disclosures, side: side)
        if arm.status == "build-failed" {
            let issues = arm.buildDiagnostics ?? []
            return BuildCauseClassifier.classify(BuildSideEvidence(
                disclosures: disclosures,
                diagnostics: issues.filter { $0.location != nil }.map(\.compilerLine),
                unlocated: issues.filter { $0.location == nil }.map(\.message),
                details: ([arm.statusDetail, headline].compactMap(\.self) + failedTargets(arm)).uniqued(),
                log: BuildSideEvidence.lines(arm.buildLog)
            ))
        }
        guard let repair = arm.repair, repair.repaired else {
            return BuildCauseClassifier.cutoffReading(disclosures)
        }
        let evidence = BuildSideEvidence(
            disclosures: disclosures, diagnostics: report.repairDiagnostics(arm.arm), details: failedTargets(arm)
        )
        let reading = BuildCauseClassifier.classify(evidence)
        guard reading.cause == .other else {
            return reading
        }
        // A repaired side built: like one built without repair (E81), it counts either cutoff
        // "not applied" disclosure ahead of compile repair, the first resolve's failure included.
        if let cutoff = BuildCauseClassifier.cutoffReading(disclosures) {
            return cutoff
        }
        guard reading.evidence == nil, let file = repair.rounds.flatMap(\.files).min() else {
            return reading
        }
        let verb = repair.rounds.contains { $0.excluded.contains(file) } ? "excluded" : "left a test out of"
        return BuildCauseReading(
            cause: .compilerOrLanguage, evidence: EvidenceScrubber.scrub("compile repair \(verb) \(file) (EX-4)")
        )
    }

    /// A repaired or failed arm's given-up test targets, one line each.
    private static func failedTargets(_ arm: TDReviewArmEntry) -> [String] {
        (arm.repair?.failedTargets ?? []).map { "test target \($0.target) not loaded: \($0.reason)" }
    }

    /// The evidence for an arm whose status buildability cannot read.
    private static func unexpected(_ name: String, _ arm: TDReviewArmEntry?) -> String {
        guard let arm else {
            return "the report has no arm \(name)"
        }
        let detail = arm.statusDetail.map { ": \($0)" } ?? ""
        return EvidenceScrubber.scrub("arm \(name) read \(arm.status)\(detail)")
    }

    /// The header lines about EX-10's cutoff or a missing `Package.resolved`, in TD-Review's order.
    static func resolutionDisclosures(_ disclosures: [String]) -> [String] {
        disclosures.filter { line in
            ["base", "head"].contains { line.hasPrefix($0 + " ") || line.hasPrefix($0 + ":") }
                && (line.contains("cutoff") || line.contains("Package.resolved"))
        }
    }

    /// The resolution lines about `side`.
    static func sideDisclosures(_ disclosures: [String], side: String) -> [String] {
        resolutionDisclosures(disclosures).filter { $0.hasPrefix(side + " ") || $0.hasPrefix(side + ":") }
    }
}

private extension Array where Element == String {
    /// The lines without repeats, first occurrence kept.
    func uniqued() -> [String] {
        var seen: Set<String> = []
        return filter { seen.insert($0).inserted }
    }
}
