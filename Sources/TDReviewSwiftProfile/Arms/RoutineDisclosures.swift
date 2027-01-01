import TDReviewCore

/// E136: the header lines that every ordinary run has, by their exact words. A line whose words change is no longer
/// found here, so the shortened provenance shows it.
enum RoutineDisclosures {
    private static let constant: Set<String> = [
        ClassificationDisclosures.renameMatching, ClassificationDisclosures.supportScope,
        ClassificationDisclosures.notBuiltForPR, SwiftPackageLayout.testSupportNotInferredDisclosure,
    ]

    static func marked(_ report: MatrixReport) -> MatrixReport {
        var copy = report
        copy.routineDisclosures = among(report.disclosures)
        return copy
    }

    static func among(_ disclosures: [String]) -> Set<String> {
        let environment = SwiftBuildEnvironment.disclosures(requested: [], inherited: [:])
        return Set(disclosures.filter { line in
            constant.contains(line) || environment.contains(line) || isStaticManifest(line) || isWholeSelection(line)
        })
    }

    /// `targets read from Package.swift without running it (D19)`, for any manifest's name.
    private static func isStaticManifest(_ line: String) -> Bool {
        let parts = SwiftPackageLayout.staticManifestDisclosure(for: "\n").split(separator: "\n")
        return line.hasPrefix(parts[0]) && line.hasSuffix(parts[1]) && !line.contains(":")
    }

    /// EX-2, EX-6: a hybrid arm ran every row that is meaningful in it, and its partner the same ones.
    private static func isWholeSelection(_ line: String) -> Bool {
        line.wholeMatch(of: /R\d\d ran \d+ test\(s\), the rows meaningful in it \(EX-2\); (?<ran>.*)/)
            .map { $0.ran.hasSuffix("ran the same selection, and those rows compare its selection cells (EX-6)") }
            ?? (line.wholeMatch(of: /R\d\d (was skipped|ran no test): no row is meaningful in it, .*/) != nil)
    }
}
