import Foundation
@testable import TDReviewCore
import Testing

/// NO-2, RP-5, E93: a failed build's log is stated once, on its arm, and its DNC(target) cells carry
/// the build's diagnostics without copying the log into every row.
@Suite("Arm build log: once per arm, not in every DNC(target) cell (NO-2, RP-5, E93)")
struct ArmBuildLogTests {
    private static let log = "error: 'workspace': Invalid manifest\nPackage.swift:56:8: error: 'f' is unavailable"
    private static let diagnostic = IssueEvidence(
        location: IssueLocation(path: "Package.swift", line: 56, column: 8), message: "'f' is unavailable"
    )

    private static func classified(_ name: String) -> ClassifiedRow {
        let key = TestKey(module: "M", suitePath: ["S"], name: name)
        return ClassifiedRow(
            key: key, baseKey: key, headKey: key, changeClass: .unchanged, framework: "xctest", file: "Tests/M/S.swift"
        )
    }

    private static let names = (0..<12).map { "t\($0)()" }

    private static var arms: [ArmResult] {
        let tests = names.map { name in
            TestRunResult(
                key: TestKey(module: "M", suitePath: ["S"], name: name), runnerID: "M.S/\(name)",
                file: "Tests/M/S.swift", cell: CellResult(outcome: .pass)
            )
        }
        let fingerprint = EnvironmentFingerprint(["toolchain": "Swift 6.4"])
        return [
            ArmResult(
                arm: .r00, status: .ran, tests: tests, fingerprint: fingerprint,
                key: ArmKeyFixture.key(.r00, fingerprint: fingerprint)
            ),
            ArmResult(
                arm: .r11, status: .buildFailed, statusDetail: "the build failed", fingerprint: fingerprint,
                buildLog: log, buildDiagnostics: [diagnostic], key: ArmKeyFixture.key(.r11, fingerprint: fingerprint)
            ),
        ]
    }

    private static var rows: [MatrixRow] {
        let classification = ClassificationResult(
            rows: names.map(classified), changedPaths: [], disclosures: [], warnings: []
        )
        return MatrixBuilder(tier: .zero, arms: arms).rows(for: classification)
    }

    @Test("NO-2: a failed build's DNC(target) cells carry its diagnostics and no copy of its log")
    func dncCellsCarryDiagnosticsOnly() {
        let cells = Self.rows.compactMap { $0.cells.first { $0.arm == .r11 }?.cell }
        #expect(cells.count == Self.names.count)
        #expect(cells.allSatisfy { $0.outcome == .dncTarget && $0.issues == [Self.diagnostic] })
        #expect(cells.allSatisfy { $0.log == nil })
    }

    @Test("RP-5: the document states the build log once, on the arm, and validates")
    func documentStatesLogOnce() throws {
        var report = try DocumentFixture.report()
        report.findings = nil
        report.linkage = nil
        report.rows = Self.rows
        report.arms = Self.arms
        let data = try MatrixRenderer.json(report)
        let text = try #require(String(data: data, encoding: .utf8))
        let encodedLog = try #require(String(data: try JSONEncoder().encode(Self.log), encoding: .utf8))
        #expect(text.components(separatedBy: encodedLog).count - 1 == 1)
        let document = try PRReportDocumentTests.json(data)
        let header = try #require(document["header"] as? [String: Any])
        let entries = try #require(header["arms"] as? [[String: Any]])
        let failed = try #require(entries.first { $0["arm"] as? String == "R11" })
        #expect(failed["build_log"] as? String == Self.log)
        #expect(entries.first { $0["arm"] as? String == "R00" }?["build_log"] == nil)
        let errors = try SchemaValidator.standard().errors(in: data)
        #expect(errors.isEmpty, "\(errors)")
    }
}
