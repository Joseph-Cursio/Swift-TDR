@testable import DocLint
import Testing

@Suite("Doc-lint file roles")
struct RepositoryLayoutTests {
    @Test("Walked files get the role that decides what is read from them", arguments: [
        ("Sources/TDReviewCore/Rules/RuleID.swift", "Sources", FileRole?.some(.swiftSource)),
        ("docs/conformance/inventory-fixture/Package.swift", "docs", .swiftSource),
        ("Probes/HybridProbe/README.md", "Probes", .projectGuide),
        ("Probes/StreamProbe/run.sh", "Probes", .shellScript),
        ("Scripts/review-in-vm.sh", "Scripts", .shellScript),
        ("Specs/TDReviewSpecs/RowSteps.swift", "Specs", .swiftSource),
        ("Specs/STEPS.md", "Specs", .projectGuide),
        ("Specs/Features/rules/unchanged.feature", "Specs", .feature),
        ("docs/conformance/ledger-pr42-m1.md", "docs", nil),
        ("Probes/StreamProbe/Captures/swift-6.4/stream.jsonl", "Probes", nil),
    ])
    func walkedRoles(path: String, directory: String, expected: FileRole?) {
        #expect(RepositoryLayout.role(ofWalked: path, under: directory) == expected)
    }

    @Test("A probe README's decision ranges are checked; a shell script's D and E tokens are not")
    func probeFiles() {
        let readme = "Decisions E1–E3 in the record."
        #expect(SyntheticSpec.violations(in: readme, role: .projectGuide, path: "Probes/X/README.md") == [
            "Probes/X/README.md:1: unknown decision E3 (in E1–E3)",
        ])
        #expect(SyntheticSpec.violations(in: "# E62 (EX-8)", role: .shellScript, path: "Probes/X/run.sh") == [
            "Probes/X/run.sh:1: unknown requirement EX-8",
        ])
    }

    @Test("A feature file's requirements, decisions and sections are checked")
    func featureFiles() {
        let feature = "Feature: F (EX-8)\n\n  # What E62 says (§17).\n  Scenario: S\n"
        #expect(SyntheticSpec.violations(in: feature, role: .feature, path: "Specs/Features/f.feature") == [
            "Specs/Features/f.feature:1: unknown requirement EX-8",
            "Specs/Features/f.feature:3: unknown decision E62",
            "Specs/Features/f.feature:3: unknown section §17",
        ])
    }
}
