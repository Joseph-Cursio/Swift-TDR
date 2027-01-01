import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

@Suite("Tool identity: the rule table's fingerprint and the toolchain line")
struct ToolIdentityTests {
    @Test("The fingerprint is the one FindingsEngine writes: 12 hex digits of the catalogue's SHA-256")
    func ruleTable() throws {
        let fingerprint = try ToolIdentity.ruleTableFingerprint()
        let expected = String(ContentHash.sha256(RuleCatalogue.text(try RuleTable.standard())).prefix(12))
        #expect(fingerprint == expected)
        #expect(fingerprint.count == 12)
    }

    @Test("The toolchain line is the first line of swift --version")
    func toolchain() throws {
        let version = "swift-driver version: 1.168.6 Apple Swift version 6.4 (swiftlang-6.4.0.34.1)\nTarget: arm64\n"
        let runner = FakeCommandRunner([CommandOutput(exitStatus: 0, stdout: Data(version.utf8), stderr: "")])
        let line = try ToolIdentity.toolchainLine(runner: runner)
        #expect(line == "swift-driver version: 1.168.6 Apple Swift version 6.4 (swiftlang-6.4.0.34.1)")
        #expect(runner.invocations == [["swift", "--version"]])
        let failing = FakeCommandRunner([CommandOutput(exitStatus: 127, stdout: Data(), stderr: "")])
        #expect(throws: CorpusError.self) { try ToolIdentity.toolchainLine(runner: failing) }
    }

    @Test("revid_dirty ignores tracked changes to the corpus outputs, never to its inputs or code")
    func dirtyOutsideTheCorpus() throws {
        let repository = try CorpusGitFixture()
        defer { repository.remove() }
        let outputs = ["ledger.json", "frame.json", "draws/x/build.json", "prs/1.json"]
        for file in outputs + ["revid.yml", "contamination.json"] {
            try repository.write("docs/corpus/\(file)", "{}\n")
        }
        try repository.write("Sources/main.swift", "print(1)\n")
        try repository.commit("initial")
        let store = CorpusStore(root: repository.root.appendingPathComponent("docs/corpus", isDirectory: true))
        let identity = {
            try ToolIdentity.current(
                repositoryContaining: repository.path, toolchain: false, excluding: store.outputPaths
            )
        }

        for file in outputs {
            try repository.write("docs/corpus/\(file)", "{\"edited\": true}\n")
        }
        #expect(try identity().revidDirty == false)
        let unexcluded = try ToolIdentity.current(repositoryContaining: repository.path, toolchain: false)
        #expect(unexcluded.revidDirty == true)

        for input in ["revid.yml", "contamination.json"] {
            try repository.write("docs/corpus/\(input)", "watchdog: 30\n")
            #expect(try identity().revidDirty == true, "\(input) is an input")
            try repository.git("checkout", "--", "docs/corpus/\(input)")
        }
        #expect(try identity().revidDirty == false)

        try repository.write("Sources/main.swift", "print(2)\n")
        #expect(try identity().revidDirty == true)
    }

    @Test("The excluded prefix is the directory relative to the root; the root itself or outside it is none")
    func relativePrefix() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-prefix-\(UUID().uuidString)")
        #expect(ToolIdentity.relativePrefix(of: root.appendingPathComponent("docs/corpus"), under: root.path)
            == "docs/corpus")
        #expect(ToolIdentity.relativePrefix(of: root, under: root.path) == nil)
        #expect(ToolIdentity.relativePrefix(of: URL(fileURLWithPath: root.path + "-other/docs"), under: root.path)
            == nil)
    }
}
