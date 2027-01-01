import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Manifests for the pipeline tests.
private enum PipelineManifests {
    static func acceptance(named name: String) -> String {
        """
        let package = Package(
            name: "Calc",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .target(name: "TestKit", dependencies: ["Lib"]),
                .testTarget(name: "LibTests", dependencies: ["Lib", "TestKit"], path: "Tests", exclude: ["Fixtures"]),
                .testTarget(name: "\(name)", dependencies: ["Lib"], path: "Acceptance"),
            ]
        )
        """
    }
}

/// The pipeline's layout, D20, D22 and D23 handling, checked on changed paths, sources,
/// disclosures and warnings, which do not depend on the inventory.
@Suite("Classification pipeline: layouts from each side's Package.swift, links, odd paths (D19–D23)")
struct PipelineLayoutTests {
    private static let prefix = "Pkg"

    @Test("D19: added and modified paths use the head layout, deleted paths the base layout (findings 14, 24)")
    func headAndBaseLayouts() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Package.swift", PipelineManifests.acceptance(named: "AcceptanceTests"))
        try fixture.write("Pkg/Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Pkg/Sources/TestKit/Kit.swift", "public let one = 1")
        try fixture.write("Pkg/Tests/RootTests.swift", "import Testing")
        try fixture.write("Pkg/Tests/Fixtures/Sample.swift", "// fixture")
        try fixture.write("Pkg/Acceptance/Old.swift", "import Testing")
        let base = try fixture.commit("base")
        try fixture.write("Pkg/Package.swift", PipelineManifests.acceptance(named: "EndToEndTests"))
        try fixture.write("Pkg/Sources/TestKit/Kit.swift", "public let one = 2")
        try fixture.write("Pkg/Tests/RootTests.swift", "import Testing\n")
        try fixture.write("Pkg/Tests/Fixtures/Sample.swift", "// fixture, edited")
        try fixture.delete("Pkg/Acceptance/Old.swift")
        try fixture.write("Pkg/Acceptance/New.swift", "import Testing")
        let head = try fixture.commit("head")

        let result = try SwiftClassification.classify(
            repository: fixture.repository,
            base: base,
            head: head,
            packagePrefix: Self.prefix
        )
        #expect(result.changedPaths == [
            ChangedPath(path: "Acceptance/New.swift", change: .added, pathClass: .test, module: "EndToEndTests"),
            ChangedPath(path: "Acceptance/Old.swift", change: .deleted, pathClass: .test, module: "AcceptanceTests"),
            ChangedPath(path: "Package.swift", change: .modified, pathClass: .manifest, module: nil),
            ChangedPath(
                path: "Sources/TestKit/Kit.swift",
                change: .modified,
                pathClass: .testSupport,
                module: "TestKit",
                dependentTestModules: ["LibTests"]
            ),
            // D19 (revised): an excluded path inside a test target is that target's resource.
            ChangedPath(
                path: "Tests/Fixtures/Sample.swift",
                change: .modified,
                pathClass: .resourceOrSnapshot,
                module: "LibTests"
            ),
            ChangedPath(path: "Tests/RootTests.swift", change: .modified, pathClass: .test, module: "LibTests"),
        ])
        #expect(result.disclosures.last == SwiftPackageLayout.staticManifestDisclosure)
    }

    @Test("D19: test sources follow each side's layout: files directly under a Tests/ root, not excluded ones")
    func sourcesFollowLayout() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let manifest = PipelineManifests.acceptance(named: "AcceptanceTests")
        try fixture.write("Pkg/Package.swift", manifest)
        try fixture.write("Pkg/Tests/RootTests.swift", "// root")
        try fixture.write("Pkg/Tests/Doubles/Fake.swift", "// double")
        try fixture.write("Pkg/Tests/Fixtures/Sample.swift", "// fixture")
        try fixture.write("Pkg/Acceptance/AccTests.swift", "// acceptance")
        try fixture.write("Pkg/Sources/TestKit/Kit.swift", "// kit")
        let sha = try fixture.commit("one")
        let repository = fixture.repository
        let blobs = try repository.blobs(at: sha, under: Self.prefix)
        let layout = SwiftPackageLayout.parse(manifest: manifest)

        let sources = try SwiftTestSources.load(
            from: repository,
            base: blobs,
            head: blobs,
            packagePrefix: Self.prefix,
            baseLayout: layout,
            headLayout: layout
        )
        let expected = ["Acceptance/AccTests.swift", "Tests/Doubles/Fake.swift", "Tests/RootTests.swift"]
        #expect(sources.base.map(\.path) == expected)
        #expect(sources.head.map(\.path) == expected)
    }

    @Test("D23: no Package.swift at the prefix in either revision is an error; one side is enough")
    func missingManifest() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Tests/LibTests/A.swift", "// a")
        try fixture.write("Package.swift", CalcPackage.manifest)
        let base = try fixture.commit("base")
        try fixture.write("Pkg/Tests/LibTests/A.swift", "// b")
        let head = try fixture.commit("head")

        let error = #expect(throws: MissingManifestError.self) {
            try SwiftClassification.classify(
                repository: fixture.repository,
                base: base,
                head: head,
                packagePrefix: "Pkg"
            )
        }
        #expect(error?.description == "no Package.swift at Pkg in base or head (D23)")
        #expect(MissingManifestError(packagePrefix: "").description == "no Package.swift at . in base or head (D23)")

        try fixture.write("Pkg/Package.swift", CalcPackage.manifest)
        let withManifest = try fixture.commit("add a manifest")
        let result = try SwiftClassification.classify(
            repository: fixture.repository,
            base: head,
            head: withManifest,
            packagePrefix: "Pkg"
        )
        // D19 (revised): both sides' layout disclosures, each prefixed with its side when they differ.
        #expect(result.disclosures.suffix(2) == [
            "base: " + SwiftPackageLayout.noManifestDisclosure,
            "head: " + SwiftPackageLayout.staticManifestDisclosure,
        ])
        let backwards = try SwiftClassification.classify(
            repository: fixture.repository,
            base: withManifest,
            head: head,
            packagePrefix: "Pkg"
        )
        #expect(backwards.disclosures.suffix(2) == [
            "base: " + SwiftPackageLayout.staticManifestDisclosure,
            "head: " + SwiftPackageLayout.noManifestDisclosure,
        ])
    }

    @Test("D20: a symlinked test file is read through its link; an unresolvable link is one warning (finding 17)")
    func symlinkedTests() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Package.swift", CalcPackage.manifest)
        try fixture.write("Pkg/Shared/SharedTests.swift", "@Test func shared() { #expect(1 == 1) }")
        try fixture.symlink("Pkg/Tests/LibTests/SharedTests.swift", to: "../../Shared/SharedTests.swift")
        try fixture.symlink("Pkg/Tests/LibTests/Broken.swift", to: "/absolute/elsewhere.swift")
        try fixture.symlink("Pkg/Tests/OtherTests/Gone.swift", to: "../../Missing.swift")
        let base = try fixture.commit("base")
        try fixture.write("Pkg/Shared/SharedTests.swift", "@Test func shared() { #expect(1 <= 1) }")
        let head = try fixture.commit("head")

        let result = try SwiftClassification.classify(
            repository: fixture.repository,
            base: base,
            head: head,
            packagePrefix: Self.prefix
        )
        #expect(result.changedPaths.contains(
            ChangedPath(
                path: "Tests/LibTests/SharedTests.swift",
                change: .modified,
                pathClass: .test,
                module: "LibTests"
            )
        ))
        #expect(result.warnings.filter { $0.contains("symbolic link") } == [
            "2 symbolic link(s) could not be resolved within the commit and were skipped (D20): "
                + "Tests/LibTests/Broken.swift, Tests/OtherTests/Gone.swift",
        ])
        #expect(result.warnings.allSatisfy { DenyList.violations(in: $0).isEmpty })

        let repository = fixture.repository
        let sources = try SwiftTestSources.load(
            from: repository,
            base: try repository.blobs(at: base, under: Self.prefix),
            head: try repository.blobs(at: head, under: Self.prefix),
            packagePrefix: Self.prefix
        )
        #expect(sources.head == [
            SourceFile(path: "Tests/LibTests/SharedTests.swift", contents: "@Test func shared() { #expect(1 <= 1) }"),
        ])
    }

    @Test("D22: a path that is not UTF-8 is classed other, never inventoried, and listed in one warning (finding 18)")
    func nonUTF8Path() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Pkg/Package.swift", CalcPackage.manifest)
        try fixture.write("Pkg/Tests/LibTests/A.swift", "// a")
        let base = try fixture.commit("base")
        try fixture.stageRawPath(Array("Pkg/Tests/LibTests/B".utf8) + [0xFF] + Array(".swift".utf8), contents: "// b")
        try fixture.stageRawPath(Array("Pkg/docs-".utf8) + [0xFE] + Array(".txt".utf8), contents: "docs")
        let head = try fixture.commitIndex("add byte-named files")

        let result = try SwiftClassification.classify(
            repository: fixture.repository,
            base: base,
            head: head,
            packagePrefix: Self.prefix
        )
        // D22 (revised): octal escapes of the invalid bytes, not replacement characters.
        #expect(result.changedPaths == [
            ChangedPath(path: #"Tests/LibTests/B\377.swift"#, change: .added, pathClass: .other, module: nil),
            ChangedPath(path: #"docs-\376.txt"#, change: .added, pathClass: .other, module: nil),
        ])
        #expect(result.warnings.contains(
            "2 path(s) not valid UTF-8, shown with octal escapes, classed other and not inventoried (D22): "
                + #"Tests/LibTests/B\377.swift, docs-\376.txt"#
        ))
        #expect(!result.rows.contains { $0.file.contains(#"\377"#) })
    }
}
