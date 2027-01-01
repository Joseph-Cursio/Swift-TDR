import Foundation
@testable import TDReviewCorpus
import TDReviewSwiftProfile
import Testing

@Suite("corpus screen: screen.json, its flat entries and the regenerated run sheet (NFR-1)")
struct ScreenDrawTests {
    @Test("Screening a draw writes screen.json and the sheet's screen columns, byte-identical on a rerun")
    func screenDraw() throws {
        let clones = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-clones-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: clones) }
        let fixture = try CorpusGitFixture(
            at: clones.appendingPathComponent(String(ScreenFixtures.databaseId), isDirectory: true)
        )
        try fixture.write("Package.swift", ScreenFixtures.manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
        let base = try fixture.commit("base")
        let merge = try fixture.commitFile("Tests/LibTests/MathTests.swift", ScreenFixtures.headTests)
        let corpus = try CorpusTemporaryDirectory()
        defer { corpus.remove() }
        let absent = String(repeating: "5", count: 40)
        let draw = ScreenFixtures.draw(
            "d1", prs: [ScreenFixtures.drawn(1, merge: merge), ScreenFixtures.drawn(2, merge: absent)]
        )
        try ScreenFixtures.record(draw, in: corpus.store)
        let record = FetchRecord(root: fixture.root.path)
        try record.write(absent: [CorpusGit.remotePullRef(1)], pullRequest: 1)
        try record.write(absent: [absent], pullRequest: 2)
        var identity = CorpusFixtures.identity
        identity.toolchainLine = "Swift version 6.4 (test)"

        let screen = try CorpusOperations.screenDraw(
            "d1", clones: clones, store: corpus.store, identity: identity, git: CorpusGitFixture.corpusGit
        )
        #expect(screen.prs.map(\.status) == [.screened, .missingCommit])
        let written = try corpus.store.read(corpus.store.drawFile("d1", "screen.json"))
        let sheet = try String(contentsOf: corpus.store.drawFile("d1", "sheet.tsv"), encoding: .utf8)
        let lines = sheet.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(lines.count == 4)
        let fields = lines[1].split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        #expect(fields.count == RunSheet.columns.count)
        #expect(fields[4] == "squash")
        #expect(fields[5] == base)
        #expect(fields[6] == merge)
        #expect(fields[7] == "dropped,modified,new")
        #expect(fields[8] == "dropped=1 modified-assertive=1 new=1 unchanged=1")
        #expect(fields[9] == "0")
        #expect(fields[10] == "none")
        #expect(Array(fields[14...]) == ["", "", "", ""])
        let missing = lines[2].split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        #expect(missing[8] == "missing-commit")

        try CorpusOperations.screenDraw(
            "d1", clones: clones, store: corpus.store, identity: identity, git: CorpusGitFixture.corpusGit
        )
        #expect(try corpus.store.read(corpus.store.drawFile("d1", "screen.json")) == written)
        #expect(try corpus.store.readScreen("d1") == screen)
        let regenerated = try CorpusOperations.regenerateSheet("d1", store: corpus.store)
        #expect(RunSheet.tsv(regenerated) == sheet)
    }

    @Test("A screened entry is one flat object; nil fields are left out")
    func flatEntry() throws {
        let result = StaticScreenFixture.result()
        let entry = ScreenEntry(
            id: "owner/repo#1", status: .screened, mergeMethod: .rebase, landedBase: "b", landedHead: "h",
            screen: ScreenFields(result)
        )
        let data = try CorpusCoding.json(entry)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["screen"] == nil)
        #expect(object["detail"] == nil)
        #expect(object["test_declaration_diff"] as? String == "not-compared")
        #expect(object["inherited_field_diff"] as? String == "same")
        #expect(object["merge_method"] as? String == "rebase")
        #expect(object["classes"] as? [String: Int] == ["new": 2])
        #expect(object["gated_targets"] as? [String: String] == ["LibTests": "target-missing"])
        #expect(object["tools_version_base"] as? String == "6.0.0")
        #expect(try CorpusCoding.decode(ScreenEntry.self, from: data) == entry)

        let unscreened = ScreenEntry(id: "owner/repo#2", status: .noManifest, detail: "no Package.swift")
        let decoded = try CorpusCoding.decode(ScreenEntry.self, from: try CorpusCoding.json(unscreened))
        #expect(decoded == unscreened)
    }

    @Test("Strata follow the class counts, changed paths and test targets")
    func strata() {
        var result = StaticScreenFixture.result()
        #expect(ScreenStrata.strata(of: result) == ["new"])
        result.classCounts = ["unchanged": 3]
        result.changedPaths = ["production": 2]
        #expect(ScreenStrata.strata(of: result) == ["no-test-change"])
        result.classCounts = ["silenced": 1, "expectation-rerecorded": 1, "support-affected": 2]
        result.changedPaths = ["test-support": 1, "resource/snapshot": 1]
        result.testDeclarationDiff = .differs
        #expect(ScreenStrata.strata(of: result) == [
            "modified", "resource-or-snapshot-paths", "silenced", "support-affected", "test-declaration",
            "test-support-paths",
        ])
        #expect(ScreenStrata.all == ScreenStrata.all.sorted())
    }

    @Test("VA-7: no-test-change ignores Support-affected rows and test paths edited without a test change")
    func noTestChangeIsVA7() {
        var result = StaticScreenFixture.result()
        result.classCounts = ["support-affected": 40]
        result.changedPaths = ["manifest": 1, "production": 2]
        #expect(ScreenStrata.strata(of: result) == ["no-test-change", "support-affected"])
        result.classCounts = ["unchanged": 3]
        result.changedPaths = ["test": 2]
        #expect(ScreenStrata.strata(of: result) == ["no-test-change"])
        for changed in ["new", "dropped", "silenced", "modified-structural", "expectation-rerecorded"] {
            result.classCounts = ["unchanged": 3, changed: 1]
            #expect(!ScreenStrata.strata(of: result).contains("no-test-change"), "\(changed)")
        }
        result.classCounts = ["new": 19]
        #expect(ScreenStrata.strata(of: result) == ["new"])
    }
}
