import Foundation
@testable import RevidCorpus
import RevidSwiftProfile
import Testing

@Suite("Static screen of a drawn pull request on a SwiftPM clone (§13.3, D19, D23)")
struct PRScreenerTests {
    /// A clones directory holding one clone, named by the fixtures' `databaseId`.
    private struct Clones {
        let directory: URL
        let fixture: CorpusGitFixture

        init() throws {
            directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("revid-corpus-clones-\(UUID().uuidString)", isDirectory: true)
            fixture = try CorpusGitFixture(
                at: directory.appendingPathComponent(String(ScreenFixtures.databaseId), isDirectory: true)
            )
        }

        var screener: PRScreener {
            PRScreener(clones: directory, git: CorpusGitFixture.corpusGit)
        }

        func remove() {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// Base: the static package with three tests. Head (one squash commit): a test dropped, one
    /// loosened, one added, a resource under the test target, `Package.resolved` and a
    /// version-specific manifest.
    private static func package(_ clones: Clones) throws -> (base: String, merge: String) {
        let fixture = clones.fixture
        try fixture.write("Package.swift", ScreenFixtures.manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
        let base = try fixture.commit("base")
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.headTests)
        try fixture.write("Tests/LibTests/Resources/data.json", "{}\n")
        try fixture.write("Package.resolved", "{}\n")
        let older = ScreenFixtures.manifest.replacingOccurrences(of: "6.0", with: "5.9")
        try fixture.write("Package@swift-5.9.swift", older)
        let merge = try fixture.commit("head (#1)")
        return (base, merge)
    }

    @Test("Classes, manifests, test targets, changed paths and strata of the landed pair")
    func screened() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let (base, merge) = try Self.package(clones)

        let entry = clones.screener.screen(ScreenFixtures.drawn(1, merge: merge))
        #expect(entry.status == .screened)
        #expect(entry.mergeMethod == .squash)
        #expect(entry.landedBase == base)
        #expect(entry.landedHead == merge)
        #expect(entry.reviewedHead == nil)
        let screen = try #require(entry.screen)
        #expect(screen.classes["dropped"] == 1)
        #expect(screen.classes["new"] == 1)
        // D10: the resource under the test target makes the untouched test Support-affected.
        #expect(screen.classes["support-affected"] == 1)
        #expect(screen.classes["unchanged"] == nil)
        #expect(screen.classes["modified-assertive"] == 1)
        #expect(screen.manifestsBase == ["Package.swift"])
        #expect(screen.manifestsHead == ["Package.swift", "Package@swift-5.9.swift"])
        #expect(screen.manifestSelectedHead == "Package.swift")
        #expect(screen.toolsVersionBase == "6.0.0")
        #expect(screen.packageResolvedBase == false)
        #expect(screen.packageResolvedHead == true)
        #expect(screen.revidYmlHead == false)
        #expect(screen.testTargetsBase == 1)
        #expect(screen.testTargetsHead == 1)
        #expect(screen.layoutStaticBase && screen.layoutStaticHead)
        #expect(screen.manifestStaticBase && screen.manifestStaticHead)
        #expect(screen.testDeclarationDiff == .same)
        #expect(screen.inheritedFieldDiff == .same)
        #expect(screen.manifestPackageLevel.isEmpty)
        #expect(screen.changedPaths["test"] == 1)
        #expect(screen.changedPaths["resource/snapshot"] == 1)
        #expect(screen.randomisedRows == 0)
        #expect(screen.randomisedChangedRows == 0)
        #expect(screen.propertyLibraryHead == false)
        #expect(screen.fuzzTargetFilesHead?.isEmpty == true)
        #expect(screen.strata == [
            "dropped", "modified", "new", "resource-or-snapshot-paths", "support-affected",
        ])
    }

    @Test("A manifest that turns non-static falls back to the convention and is not compared")
    func dynamicManifest() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let fixture = clones.fixture
        try fixture.write("Package.swift", ScreenFixtures.manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
        try fixture.commit("base")
        let merge = try fixture.commitFile("Package.swift", ScreenFixtures.dynamicManifest)

        let screen = try #require(clones.screener.screen(ScreenFixtures.drawn(2, merge: merge)).screen)
        #expect(screen.layoutStaticBase)
        #expect(!screen.layoutStaticHead)
        #expect(!screen.manifestStaticHead)
        #expect(screen.testTargetsHead == 1)
        #expect(screen.testDeclarationDiff == .notCompared)
        #expect(screen.inheritedFieldDiff == .notCompared)
        #expect(!screen.manifestPackageLevel.isEmpty)
        #expect(SheetRow.declarationText(screen) == "not-compared")
    }

    @Test("A first property-test library and a property check: randomised rows and a test-declaration diff")
    func propertyLibrary() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let fixture = clones.fixture
        try fixture.write("Package.swift", ScreenFixtures.manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
        try fixture.commit("base")
        try fixture.write("Package.swift", ScreenFixtures.propertyManifest)
        try fixture.write("Tests/LibTests/PropertyTests.swift", ScreenFixtures.propertyTests)
        let merge = try fixture.commit("property tests (#7)")

        let screen = try #require(clones.screener.screen(ScreenFixtures.drawn(7, merge: merge)).screen)
        #expect(screen.randomisedRows == 1)
        #expect(screen.randomisedChangedRows == 1)
        #expect(!screen.propertyLibraryBase)
        #expect(screen.propertyLibraryHead)
        #expect(screen.propertyLibraryNewTargets == ["LibTests"])
        #expect(screen.testDeclarationDiff == .differs)
        #expect(screen.gatedTargets["LibTests"] == "target-declaration")
        #expect(screen.strata.contains("test-declaration"))
        #expect(SheetRow.declarationText(screen) == "test-declaration")
    }

    @Test("VA-9 (e): Swift files declaring LLVMFuzzerTestOneInput at the landed head, nested packages included")
    func fuzzTargets() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let fixture = clones.fixture
        try fixture.write("Package.swift", ScreenFixtures.manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
        try fixture.write("Fuzz/Package.swift", ScreenFixtures.manifest)
        try fixture.write("Fuzz/Sources/Fuzz Target/main.swift", """
            @_cdecl( "LLVMFuzzerTestOneInput" )
            public func fuzz(_ data: UnsafePointer<UInt8>, _ size: Int) -> CInt { 0 }
            """)
        try fixture.write("Fuzz/harness.c", "int LLVMFuzzerTestOneInput(const char *d, long n) { return 0; } "
            + "// @_cdecl(\"LLVMFuzzerTestOneInput\")\n")
        try fixture.write("Sources/Lib/Other.swift", "@_cdecl(\"LLVMFuzzerTestOneInputs\") func other() {}\n")
        try fixture.commit("base")
        try fixture.write("Sources/Lib/Entry.swift", "@_cdecl(\"LLVMFuzzerTestOneInput\") func entry() {}\n")
        let merge = try fixture.commit("root fuzz target (#9)")
        // Attributes outside the landed head's objects change nothing: grep reads every file as text.
        try fixture.write(".gitattributes", "*.swift binary -diff\n")
        try fixture.write(".git/info/attributes", "*.swift binary -diff\n")

        let screen = try #require(clones.screener.screen(ScreenFixtures.drawn(9, merge: merge)).screen)
        #expect(screen.fuzzTargetFilesHead == ["Fuzz/Sources/Fuzz Target/main.swift", "Sources/Lib/Entry.swift"])
    }

    @Test("A package without test targets is the no-test-target stratum")
    func noTestTarget() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let fixture = clones.fixture
        let manifest = ScreenFixtures.manifest.replacingOccurrences(
            of: "        .testTarget(name: \"LibTests\", dependencies: [\"Lib\"]),\n", with: ""
        )
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.commit("base")
        let merge = try fixture.commitFile("Sources/Lib/Lib.swift", ScreenFixtures.library + "\n// changed\n")

        let screen = try #require(clones.screener.screen(ScreenFixtures.drawn(3, merge: merge)).screen)
        #expect(screen.testTargetsBase == 0)
        #expect(screen.testTargetsHead == 0)
        #expect(screen.classes.isEmpty)
        #expect(screen.changedPaths == ["production": 1])
        #expect(screen.strata == ["no-test-change", "no-test-target"])
    }

    @Test("No Package.swift at either side is no-manifest (D23)")
    func noManifest() throws {
        let clones = try Clones()
        defer { clones.remove() }
        try clones.fixture.commitFile("README.md", "one\n")
        let merge = try clones.fixture.commitFile("README.md", "two\n")

        let entry = clones.screener.screen(ScreenFixtures.drawn(4, merge: merge))
        #expect(entry.status == .noManifest)
        #expect(entry.mergeMethod == .squash)
        #expect(entry.screen == nil)
        #expect(entry.detail?.contains("D23") == true)
    }

    @Test("A merge commit missing from the clone, or a missing clone, is missing-commit")
    func missingCommit() throws {
        let clones = try Clones()
        defer { clones.remove() }
        try clones.fixture.commitFile("README.md", "one\n")
        let absent = String(repeating: "2", count: 40)

        let entry = clones.screener.screen(ScreenFixtures.drawn(5, merge: absent))
        #expect(entry.status == .missingCommit)
        #expect(entry.detail == "the merge commit \(absent) is not in the clone")
        #expect(entry.mergeMethod == nil)

        let elsewhere = clones.screener.screen(ScreenFixtures.drawn(6, merge: absent, databaseId: 1))
        #expect(elsewhere.status == .missingCommit)
        #expect(elsewhere.detail == "no clone of the repository (run corpus fetch)")
    }

    @Test("VA-9 (a): an untouched property test counts in randomised_rows, not randomised_changed_rows")
    func randomisedChangedRows() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let fixture = clones.fixture
        try fixture.write("Package.swift", ScreenFixtures.propertyManifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/PropertyTests.swift", ScreenFixtures.propertyTests)
        try fixture.commit("base")
        let production = try fixture.commitFile("Sources/Lib/Lib.swift", ScreenFixtures.library + "\n// changed\n")
        let untouched = try #require(clones.screener.screen(ScreenFixtures.drawn(8, merge: production)).screen)
        #expect(untouched.randomisedRows == 1)
        #expect(untouched.randomisedChangedRows == 0)
        #expect(untouched.strata.contains("no-test-change"))

        let edited = ScreenFixtures.propertyTests.replacingOccurrences(
            of: "#expect(add(value, 0) == value)", with: "#expect(add(0, value) == value)"
        )
        let modified = try fixture.commitFile("Tests/LibTests/PropertyTests.swift", edited)
        let changed = try #require(clones.screener.screen(ScreenFixtures.drawn(9, merge: modified)).screen)
        #expect(changed.randomisedRows == 1)
        #expect(changed.randomisedChangedRows == 1)
        #expect(changed.strata.contains("modified"))
    }

    @Test("VA-7: a Package.swift-only change is support-affected and still no-test-change (D11)")
    func manifestOnlyChange() throws {
        let clones = try Clones()
        defer { clones.remove() }
        let fixture = clones.fixture
        try fixture.write("Package.swift", ScreenFixtures.manifest)
        try fixture.write("Sources/Lib/Lib.swift", ScreenFixtures.library)
        try fixture.write("Tests/LibTests/MathTests.swift", ScreenFixtures.baseTests)
        try fixture.commit("base")
        let merge = try fixture.commitFile("Package.swift", ScreenFixtures.manifest + "\n// a comment\n")
        let screen = try #require(clones.screener.screen(ScreenFixtures.drawn(10, merge: merge)).screen)
        #expect(screen.classes == ["support-affected": 3])
        #expect(screen.strata.contains("support-affected"))
        #expect(screen.strata.contains("no-test-change"))
    }
}
