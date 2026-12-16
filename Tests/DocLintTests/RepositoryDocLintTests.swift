import DocLint
import Foundation
import Testing

@Suite("Doc-lint over this repository")
struct RepositoryDocLintTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    @Test("Every requirement, decision and section reference resolves (M0 doc-lint)")
    func everyReferenceResolves() throws {
        let report = try DocLinter.lint(root: Self.root)
        let listing = report.violations.map(\.description).joined(separator: "\n")
        #expect(report.violations.isEmpty, "\(report.summary)\n\(listing)")
    }

    @Test("The definitions read from the PRD and the decision records are the full sets")
    func definitionsAreRead() throws {
        func source(_ path: String, _ role: FileRole) throws -> SourceText {
            let text = try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            return SourceText(path: path, text: text, role: role)
        }
        let definitions = try Definitions.parse(
            specification: source(RepositoryLayout.specification, .specification),
            decisionRecords: [
                DecisionRecord(source: source(RepositoryLayout.classificationDecisions, .decisionRecord), letter: "D"),
                DecisionRecord(source: source(RepositoryLayout.executionDecisions, .decisionRecord), letter: "E"),
            ]
        )
        for id in ["IN-1", "SW-1a", "SW-16b", "SW-33", "UC-5d", "NFR-29", "OQ-20", "G-10", "NG-8", "RK-19"] {
            #expect(definitions.requirements[id] != nil, "\(id)")
        }
        for id in ["§1", "§7.7", "§12.10", "§17", "§A", "§A.5"] {
            #expect(definitions.sections[id] != nil, "\(id)")
        }
        #expect((1...24).allSatisfy { definitions.decisions["D\($0)"] != nil })
        #expect((1...81).allSatisfy { definitions.decisions["E\($0)"] != nil })
        #expect(definitions.requirements.count > 250)
    }

    @Test("The walk reads the expected file kinds and many references")
    func scope() throws {
        let files = RepositoryLayout.files(under: Self.root)
        let paths = Set(files.map(\.path))
        #expect(paths.contains(RepositoryLayout.specification))
        #expect(paths.contains("docs/rules.md"))
        #expect(paths.contains("CLAUDE.md"))
        #expect(paths.contains("Package.swift"))
        #expect(paths.contains("Probes/StreamProbe/README.md"))
        #expect(paths.contains("Probes/StreamProbe/run.sh"))
        #expect(paths.contains("Specs/README.md"))
        #expect(paths.contains("Specs/Features/rules/unchanged.feature"))
        #expect(paths.contains("docs/conformance/inventory-fixture/Package.swift"))
        #expect(!paths.contains { $0.hasPrefix("docs/conformance/") && !$0.hasSuffix(".swift") })
        #expect(!paths.contains { $0.contains("/.build/") })
        #expect(files.map(\.path) == files.map(\.path).sorted())
        let roles = Dictionary(files.map { ($0.path, $0.role) }) { first, _ in first }
        #expect(roles["Probes/HybridProbe/README.md"] == .projectGuide)
        #expect(roles["Probes/StreamProbe/run.sh"] == .shellScript)
        let report = try DocLinter.lint(root: Self.root)
        #expect(report.referenceCount > 3_000)
    }
}
