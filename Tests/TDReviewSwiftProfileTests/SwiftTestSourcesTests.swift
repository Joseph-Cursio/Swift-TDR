import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// The pipeline's inputs, read from git without the inventory or the classifier, so this
/// suite runs while those are still being built.
@Suite("Classification inputs: test sources and changed paths from two commits")
struct SwiftTestSourcesTests {
    @Test("Only Tests/<Target>/**.swift is read, per side, sorted, and non-UTF-8 files become warnings")
    func testSources() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Package.swift", CalcPackage.manifest)
        try fixture.write("Pkg/Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Pkg/Tests/LibTests/MathTests.swift", CalcPackage.baseMathTests)
        try fixture.write("Pkg/Tests/LibTests/Fixtures/data.json", "{}")
        try fixture.write("Pkg/Tests/README.md", "tests")
        try fixture.write("Pkg/Tests/LinuxMain.swift", "// not in a target")
        try fixture.write("Pkg/Tests/OtherTests/OtherTests.swift", CalcPackage.otherTests)
        try fixture.write("Pkg/Tests/OtherTests/Latin1.swift", Data([0x2F, 0x2F, 0x20, 0xE9, 0x0A]))
        try fixture.write("Outside/Tests/XTests/X.swift", "// another package")
        let base = try fixture.commit("base")
        try fixture.write("Pkg/Tests/LibTests/MathTests.swift", CalcPackage.headMathTests)
        try fixture.delete("Pkg/Tests/OtherTests/OtherTests.swift")
        try fixture.write("Pkg/Tests/LibTests/Helpers.swift", CalcPackage.helpers(1))
        let head = try fixture.commit("head")
        let repository = fixture.repository

        let sources = try SwiftTestSources.load(
            from: repository,
            base: try repository.blobs(at: base, under: "Pkg"),
            head: try repository.blobs(at: head, under: "Pkg"),
            packagePrefix: "Pkg"
        )
        #expect(sources.base == [
            SourceFile(path: "Tests/LibTests/MathTests.swift", contents: CalcPackage.baseMathTests),
            SourceFile(path: "Tests/OtherTests/OtherTests.swift", contents: CalcPackage.otherTests),
        ])
        #expect(sources.head == [
            SourceFile(path: "Tests/LibTests/Helpers.swift", contents: CalcPackage.helpers(1)),
            SourceFile(path: "Tests/LibTests/MathTests.swift", contents: CalcPackage.headMathTests),
        ])
        #expect(sources.warnings == [
            "skipped Tests/OtherTests/Latin1.swift at base: not valid UTF-8, so its tests are not inventoried",
            "skipped Tests/OtherTests/Latin1.swift at head: not valid UTF-8, so its tests are not inventoried",
        ])
        #expect(sources.warnings.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    @Test("Changed paths carry their IN-6 class and module, sorted, relative to the package")
    func changedPaths() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", CalcPackage.manifest)
        try fixture.write("Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Tests/LibTests/MathTests.swift", CalcPackage.baseMathTests)
        try fixture.write(".swiftlint.yml", "included: [Sources]")
        let base = try fixture.commit("base")
        try fixture.write("Package.resolved", "{}")
        try fixture.write("Sources/Lib/Lib.swift", CalcPackage.library + "\n// edited")
        try fixture.write("Tests/LibTests/__Snapshots__/view.png", Data([0x89, 0x50]))
        try fixture.delete("Tests/LibTests/MathTests.swift")
        try fixture.delete(".swiftlint.yml")
        try fixture.write("notes.txt", "n")
        let head = try fixture.commit("head")
        let repository = fixture.repository

        let paths = SwiftClassification.changedPaths(
            base: try repository.blobs(at: base, under: ""),
            head: try repository.blobs(at: head, under: ""),
            packagePrefix: ""
        )
        #expect(paths == [
            ChangedPath(path: ".swiftlint.yml", change: .deleted, pathClass: .providerConfig, module: nil),
            ChangedPath(path: "Package.resolved", change: .added, pathClass: .manifest, module: nil),
            ChangedPath(path: "Sources/Lib/Lib.swift", change: .modified, pathClass: .production, module: nil),
            ChangedPath(
                path: "Tests/LibTests/MathTests.swift",
                change: .deleted,
                pathClass: .test,
                module: "LibTests"
            ),
            ChangedPath(
                path: "Tests/LibTests/__Snapshots__/view.png",
                change: .added,
                pathClass: .resourceOrSnapshot,
                module: "LibTests"
            ),
            ChangedPath(path: "notes.txt", change: .added, pathClass: .other, module: nil),
        ])
    }
}
