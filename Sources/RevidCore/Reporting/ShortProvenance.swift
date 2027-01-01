/// RP-1 in the terminal without `--provenance` (E136): the commits, the tools, the limits every reader needs, and
/// whatever this run has of its own. What is the same in every ordinary run is left out. A line it doesn't know stays.
enum ShortProvenance {
    static let heading = "Provenance: shortened (--provenance prints all of it)"

    static func lines(_ report: MatrixReport, findings: FindingsReport) -> [String] {
        var lines = ["  \(report.header.versionLine)"]
        lines.append("  base: \(report.header.base) (\(ClassificationTextQuoting.quoted(report.header.baseSelection)))")
        lines.append("  head: \(report.header.head) (\(ClassificationTextQuoting.quoted(report.header.headSelection)))")
        lines.append("  package: \(ClassificationTextQuoting.quoted(report.header.packagePath))")
        lines += armLines(report)
        lines += environmentLines(report.arms)
        lines.append(repetitionLine(report.repetition))
        if !report.controls.isEmpty {
            lines.append("  pinned controls (EX-11): \(report.controls.count), each of which may mask some bugs")
        }
        lines += configLines(report.config)
        let own = report.disclosures.filter { !report.routineDisclosures.contains($0) }
            + findingsLines(findings, linkage: report.linkage) + [MatrixRenderer.integrityLimit]
        return lines + own.map { "  · \($0)" }
    }

    /// NFR-1: the total alone, set apart as the whole block is.
    static func timingLines(_ report: MatrixReport) -> [String] {
        report.timing.map { timing in
            let asleep = timing.suspendedSeconds.map { ", of which the machine slept \(TimingRenderer.seconds($0))" }
            return ["", "\(TimingRenderer.shortHeading) \(TimingRenderer.seconds(timing.totalSeconds))\(asleep ?? "")"]
        } ?? []
    }

    /// The tier and how many tests each arm ran; an arm that isn't ordinary has lines of its own.
    private static func armLines(_ report: MatrixReport) -> [String] {
        var counts: [String] = []
        var others: [String] = []
        for arm in report.arms {
            let details = MatrixRenderer.armDetailLines(arm).filter { line in
                !routineDetails.contains { line.hasPrefix($0) }
            }
            if arm.status == .ran, arm.statusDetail == nil, arm.isolatedReruns == 0, arm.buildDiagnostics.isEmpty,
               details.isEmpty {
                counts.append("\(arm.arm.rawValue) \(arm.tests.count)")
            } else {
                others += MatrixRenderer.armStatusLines(arm) + details
            }
        }
        let read = counts.isEmpty ? "" : "; tests read: " + counts.joined(separator: ", ")
        let arms = report.tier.arms.map(\.rawValue).joined(separator: ", ")
        return ["  tier \(report.tier.rawValue): \(arms)\(read)"] + others
    }

    private static let routineDetails = ["    tests swapped in: ", "    selection run for "]

    /// EX-10: the system and the compiler; all of the fingerprints when the arms' differ.
    private static func environmentLines(_ arms: [ArmResult]) -> [String] {
        let lines = MatrixRenderer.fingerprintLines(arms).filter { !$0.contains(" channels: ") }
        let isShared = !lines.contains { line in Arm.allCases.contains { line.hasPrefix("  \($0.rawValue) ") } }
        let shown = ["architecture", "locale", "os", "toolchain"]
        return isShared ? lines.filter { line in shown.contains { line.hasPrefix("  \($0): ") } } : lines
    }

    private static func repetitionLine(_ repetition: RepetitionProtocol) -> String {
        guard max(repetition.runs, repetition.hybridRuns) > 1 else {
            return MatrixRenderer.repetitionLine(repetition)
        }
        let hybrid = repetition.hybridRuns == repetition.runs ? "" : " (hybrid cells \(repetition.hybridRuns))"
        return "  repetitions (EX-5): \(repetition.runs) runs of each result that differs\(hybrid), "
            + "\(repetition.repeatedRows) rows; \(repetition.detectionPower)"
    }

    /// CF-3: the file, and the values that aren't the profile's own.
    private static func configLines(_ config: ConfigReport?) -> [String] {
        guard var config else {
            return []
        }
        config.entries.removeAll { $0.source == ConfigEntry.profileDefault }
        return config.lines.map { "  \($0)" }
    }

    private static func findingsLines(_ findings: FindingsReport, linkage: LinkageReport?) -> [String] {
        var lines: [String] = []
        let uncovered = findings.disabled.filter { $0.reason == DisabledRule.noCoverage }
        if !uncovered.isEmpty {
            let rules = uncovered.map { disabled in
                disabled.rules.map(\.rawValue).joined(separator: ", ")
                    + (disabled.scope == "all" ? "" : " (\(disabled.scope))")
            }
            lines.append("coverage: none, so these rules are disabled: \(rules.joined(separator: ", "))")
        }
        lines += findings.disabled.filter { $0.reason != DisabledRule.noCoverage }
            .map(FindingsProvenance.disabledLine)
        if linkage?.state != .built {
            lines.append(FindingsProvenance.linkageLine(linkage))
        }
        lines += linkage?.disclosures ?? []
        if findings.knownFlaky.listed > 0 {
            lines += FindingsProvenance.knownFlakyLines(findings.knownFlaky)
        }
        lines += FindingsProvenance.exceptionLines(findings)
        lines.append("not built: a serial run that confirms the changed results (EX-7), a measured error rate for any "
            + "rule (NZ-4)")
        return lines
    }
}
