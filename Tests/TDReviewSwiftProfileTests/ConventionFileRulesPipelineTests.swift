import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E99 through the classification and the linkage: under the D19 convention fallback, a file SwiftPM
/// would not build (swift-system #367's manifest-excluded `CMakeLists.txt`) reads `other`, is listed
/// in the IN-6 warning, has no production hunk, and still keys the production partition (IN-2) and
/// blocks the test-only reading (E47).
@Suite("E99: a file SwiftPM would not build, under the convention fallback, from two commits")
struct ConventionFileRulesPipelineTests {
    private static let cmake = "Sources/Lib/CMakeLists.txt"

    /// A manifest the layout cannot read (`exclude:` through a variable), as swift-system's is.
    private static let dynamicManifest = """
        let files = ["CMakeLists.txt"]
        let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
            .target(name: "Lib", exclude: files),
            .testTarget(name: "LibTests", dependencies: ["Lib"]),
        ])
        """

    /// The same package with a static manifest.
    private static let staticManifest = """
        let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
            .target(name: "Lib"),
            .testTarget(name: "LibTests", dependencies: ["Lib"]),
        ])
        """

    private static let tests = """
        import Testing
        import Lib

        @Test func one() {
            #expect(Lib.one == 1)
        }
        """

    /// The base commit: `manifest`, `Lib.swift`, the CMake file and one test file.
    private static func base(_ fixture: PackageRepositoryFixture, manifest: String) throws -> String {
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/Lib.swift", "public enum Lib {\n    public static let one = 1\n}\n")
        try fixture.write(cmake, "add_library(Lib\n  Lib.swift)\n")
        try fixture.write("Tests/LibTests/LibTests.swift", tests)
        return try fixture.commit("base")
    }

    private static func analyze(_ fixture: PackageRepositoryFixture, _ base: String, _ head: String) throws
        -> (SwiftRevisionAnalysis, LinkageReport) {
        let analysis = try SwiftClassification.analyze(
            repository: fixture.repository, base: base, head: head, packagePrefix: ""
        )
        let input = SwiftLinkageInput(
            repository: fixture.repository, base: base, head: head, packagePrefix: "", analysis: analysis
        )
        return (analysis, try SwiftLinkage.build(input))
    }

    @Test("A modified CMakeLists.txt reads other with an IN-6 warning and no hunk; Lib.swift keeps its hunk")
    func modified() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture, manifest: Self.dynamicManifest)
        try fixture.write(Self.cmake, "add_library(Lib\n  Lib.swift\n  More.swift)\n")
        try fixture.write("Sources/Lib/Lib.swift", "public enum Lib {\n    public static let one = 2 - 1\n}\n")
        let head = try fixture.commit("head")

        let (analysis, linkage) = try Self.analyze(fixture, base, head)
        let result = analysis.result
        #expect(result.changedPaths == [
            ChangedPath(path: Self.cmake, change: .modified, pathClass: .other, module: nil),
            ChangedPath(path: "Sources/Lib/Lib.swift", change: .modified, pathClass: .production, module: nil),
        ])
        #expect(result.warnings.filter { $0.contains("(IN-6)") }
            == ["1 changed path(s) not classified (IN-6): Sources/Lib/CMakeLists.txt"])
        // IN-2: the key still reads the change, since `other` keys the production partition.
        #expect(analysis.base.partitions.production != analysis.head.partitions.production)
        #expect(analysis.base.partitions.test == analysis.head.partitions.test)
        // CL-7 diffs production paths only.
        #expect(linkage.hunks.map(\.path) == ["Sources/Lib/Lib.swift"])
        #expect(!linkage.hunks.contains { $0.path == Self.cmake })
    }

    @Test("A PR changing only CMakeLists.txt shows no production hunk and the IN-6 warning, and is not test-only")
    func onlyNonBuiltFile() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture, manifest: Self.dynamicManifest)
        try fixture.write(Self.cmake, "add_library(Lib STATIC\n  Lib.swift)\n")
        let head = try fixture.commit("head")

        let (analysis, linkage) = try Self.analyze(fixture, base, head)
        #expect(analysis.result.changedPaths.map(\.pathClass) == [.other])
        let warning = "1 changed path(s) not classified (IN-6): Sources/Lib/CMakeLists.txt"
        #expect(analysis.result.warnings.contains(warning))
        #expect(linkage.hunks.isEmpty)
        // E47: an unclassified path is a possible production change, so C2, C3 and X2 do not read it as test-only.
        let diff = ProductionDiff(analysis.result.changedPaths)
        #expect(!diff.testOnly)
        #expect(diff.productionOnly)
        #expect(analysis.base.partitions.production != analysis.head.partitions.production)
        #expect(analysis.result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("Base by convention, head static: a deleted CMakeLists.txt no longer adds Lib to C4's touched modules")
    func baseFallbackStaticHead() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture, manifest: Self.dynamicManifest)
        try fixture.write("Package.swift", Self.staticManifest)
        try fixture.delete(Self.cmake)
        let head = try fixture.commit("head")

        let (analysis, linkage) = try Self.analyze(fixture, base, head)
        // D19: a deleted path is placed with the base layout, the convention here.
        #expect(analysis.result.changedPaths == [
            ChangedPath(path: "Package.swift", change: .modified, pathClass: .manifest, module: nil),
            ChangedPath(path: Self.cmake, change: .deleted, pathClass: .other, module: nil),
        ])
        #expect(linkage.hunks.isEmpty)
        // C4 reads the head's module reach and the hunks' modules: before E99 the deleted file was a
        // production hunk of module Lib; now no module is touched, which SwiftPM agrees with.
        #expect(linkage.moduleReach == ModuleReach(reach: ["LibTests": ["Lib"]]))
        #expect(Set(linkage.hunks.compactMap(\.module)).isEmpty)
    }
}
