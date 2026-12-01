@testable import DocLint
import Testing

@Suite("Doc-lint file roles")
struct RepositoryLayoutTests {
    @Test("Walked files get the role that decides what is read from them", arguments: [
        ("Sources/RevidCore/Rules/RuleID.swift", "Sources", FileRole?.some(.swiftSource)),
        ("docs/conformance/inventory-fixture/Package.swift", "docs", .swiftSource),
        ("Probes/HybridProbe/README.md", "Probes", .projectGuide),
        ("Probes/StreamProbe/run.sh", "Probes", .shellScript),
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
}
