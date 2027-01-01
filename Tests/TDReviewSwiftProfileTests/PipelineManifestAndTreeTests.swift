import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Sources for the pipeline tests of revised D19, D20 and D22.
private enum RoundTwoPackage {
    static let fooTests = """
        import Testing

        @Suite struct FooTests {
            @Test func testA() {
                #expect(1 + 1 == 2)
            }
        }
        """

    static let phantomTests = """
        import Testing

        @Suite struct SampleProjectTests {
            @Test func testFixture() {
                #expect(Bool(true))
            }
        }
        """

    static func staticManifest(_ testTarget: String) -> String {
        """
        let package = Package(
            name: "P",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                \(testTarget),
            ]
        )
        """
    }
}

/// Classification pipeline with revised D19 (both sides' disclosures, versioned manifests,
/// resources and excludes in test targets), D20 (directory links) and D22 (escaped paths).
@Suite("Pipeline: both layouts' disclosures, versioned manifests, resources, directory links, escaped paths")
struct PipelineManifestAndTreeTests {
    private static func classify(_ fixture: PackageRepositoryFixture, _ base: String, _ head: String) throws
        -> ClassificationResult {
        try SwiftClassification.classify(repository: fixture.repository, base: base, head: head, packagePrefix: "")
    }

    @Test("N2: a base manifest that is not static is disclosed next to the head's, each with its side")
    func bothSidesDisclosed() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let target = #".testTarget(name: "FooTests", dependencies: ["Lib"], path: "UnitTests")"#
        let rooted = "\nfor t in package.targets { t.path = nil }\n"
        try fixture.write("Package.swift", RoundTwoPackage.staticManifest(target) + rooted)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("UnitTests/FooTests.swift", RoundTwoPackage.fooTests)
        let base = try fixture.commit("base")
        try fixture.write("Package.swift", RoundTwoPackage.staticManifest(target))
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        #expect(result.disclosures.contains("base: " + SwiftPackageLayout.conventionFallbackDisclosure))
        #expect(result.disclosures.contains("head: " + SwiftPackageLayout.staticManifestDisclosure))
        #expect(!result.disclosures.contains(SwiftPackageLayout.staticManifestDisclosure))

        let same = try Self.classify(fixture, head, head)
        #expect(same.disclosures.filter { $0.contains("(D19)") } == [SwiftPackageLayout.staticManifestDisclosure])
    }

    @Test("N1: with no products:, a production-only edit stays production and leaves the tests Unchanged")
    func noProducts() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", """
            let package = Package(name: "App", targets: [
                .target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"]),
            ])
            """)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Tests/LibTests/FooTests.swift", RoundTwoPackage.fooTests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 2")
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        #expect(result.changedPaths == [
            ChangedPath(path: "Sources/Lib/Lib.swift", change: .modified, pathClass: .production, module: nil),
        ])
        #expect(result.rows.map(\.changeClass) == [.unchanged])
        #expect(result.disclosures.contains { $0.contains("SW-10") && $0.contains("not inferred") })
    }

    @Test("N3: products: that are not static are disclosed: SW-10 test-support targets are not inferred")
    func productsNotStatic() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", """
            let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])] + [], targets: [
                .target(name: "Lib"),
                .target(name: "Support", dependencies: ["Lib"]),
                .testTarget(name: "LibTests", dependencies: ["Lib", "Support"]),
            ])
            """)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Tests/LibTests/FooTests.swift", RoundTwoPackage.fooTests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Support/Support.swift", "public let two = 2")
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        #expect(result.disclosures.contains { $0.contains("products:") && $0.contains("SW-10") })
    }

    @Test("N5: the layout comes from Package@swift-6.0.swift when SwiftPM would pick it, and says so")
    func versionedManifest() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", RoundTwoPackage.staticManifest(#".testTarget(name: "FooTests")"#))
        try fixture.write(
            "Package@swift-6.0.swift",
            RoundTwoPackage.staticManifest(#".testTarget(name: "FooTests", dependencies: ["Lib"], path: "Tests/Unit")"#)
        )
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Tests/Unit/FooTests.swift", RoundTwoPackage.fooTests)
        let base = try fixture.commit("base")
        let edited = RoundTwoPackage.fooTests.replacingOccurrences(of: "==", with: "<=")
        try fixture.write("Tests/Unit/FooTests.swift", edited)
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        #expect(result.changedPaths == [
            ChangedPath(path: "Tests/Unit/FooTests.swift", change: .modified, pathClass: .test, module: "FooTests"),
        ])
        #expect(result.rows.map(\.key) == [TestKey(module: "FooTests", suitePath: ["FooTests"], name: "testA()")])
        #expect(result.disclosures.contains("targets read from Package@swift-6.0.swift without running it (D19)"))
    }

    @Test("E84: each side compares its own Package.swift and candidate tools versions")
    func toolsVersionsPerSide() throws {
        // swift-async-algorithms' shape: Package.swift declares a test target that the older
        // Package@swift-5.8.swift lacks. At base Package.swift declares 5.7, so the candidate is
        // read; at head it declares 6.2, so Package.swift is read.
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let foo = #".testTarget(name: "FooTests", dependencies: ["Lib"])"#
        let both = foo + ",\n" + #".testTarget(name: "AsyncTests", dependencies: ["Lib"])"#
        let older = "// swift-tools-version:5.8\n" + RoundTwoPackage.staticManifest(foo)
        try fixture.write("Package@swift-5.8.swift", older)
        try fixture.write("Package.swift", "// swift-tools-version:5.7\n" + RoundTwoPackage.staticManifest(both))
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Tests/FooTests/FooTests.swift", RoundTwoPackage.fooTests)
        let asyncTests = RoundTwoPackage.fooTests.replacingOccurrences(of: "FooTests", with: "AsyncTests")
        try fixture.write("Tests/AsyncTests/AsyncTests.swift", asyncTests)
        let base = try fixture.commit("base")
        try fixture.write("Package.swift", "// swift-tools-version:6.2\n" + RoundTwoPackage.staticManifest(both))
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        let asyncKey = TestKey(module: "AsyncTests", suitePath: ["AsyncTests"], name: "testA()")
        #expect(result.rows.map(\.key).contains(asyncKey))
        #expect(result.disclosures.contains("base: targets read from Package@swift-5.8.swift without running it (D19)"))
        #expect(result.disclosures.contains("head: targets read from Package.swift without running it (D19)"))
    }

    @Test("N4: a fixture under a test target's .copy resource is not inventoried; its edit marks the target")
    func resourceFixtures() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let target = #".testTarget(name: "FooTests", dependencies: ["Lib"], resources: [.copy("Fixtures")])"#
        try fixture.write("Package.swift", RoundTwoPackage.staticManifest(target))
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Tests/FooTests/FooTests.swift", RoundTwoPackage.fooTests)
        let fixturePath = "Tests/FooTests/Fixtures/SampleProject/SampleProjectTests.swift"
        try fixture.write(fixturePath, RoundTwoPackage.phantomTests)
        let base = try fixture.commit("base")
        try fixture.write(fixturePath, RoundTwoPackage.phantomTests.replacingOccurrences(of: "true", with: "false"))
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        #expect(result.changedPaths == [
            ChangedPath(path: fixturePath, change: .modified, pathClass: .resourceOrSnapshot, module: "FooTests"),
        ])
        #expect(result.rows.map(\.key.name) == ["testA()"])
        #expect(result.rows.first?.changeClass == .supportAffected)
        #expect(result.rows.first?.supportCauses == [SupportCause(kind: .resource, path: fixturePath)])
    }

    @Test("D19: an excluded snapshot inside a test target is resource/snapshot and marks it; outside, other")
    func excludedSnapshots() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let target = #".testTarget(name: "FooTests", dependencies: ["Lib"], exclude: ["__Snapshots__"])"#
        try fixture.write("Package.swift", RoundTwoPackage.staticManifest(target).replacingOccurrences(
            of: #".target(name: "Lib")"#,
            with: #".target(name: "Lib", exclude: ["Notes"])"#
        ))
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Sources/Lib/Notes/n.md", "one")
        try fixture.write("Tests/FooTests/FooTests.swift", RoundTwoPackage.fooTests)
        try fixture.write("Tests/FooTests/__Snapshots__/FooTests/testA.1.txt", "one")
        let base = try fixture.commit("base")
        try fixture.write("Sources/Lib/Notes/n.md", "two")
        try fixture.write("Tests/FooTests/__Snapshots__/FooTests/testA.1.txt", "two")
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        let snapshot = "Tests/FooTests/__Snapshots__/FooTests/testA.1.txt"
        #expect(result.changedPaths == [
            ChangedPath(path: "Sources/Lib/Notes/n.md", change: .modified, pathClass: .other, module: nil),
            ChangedPath(path: snapshot, change: .modified, pathClass: .resourceOrSnapshot, module: "FooTests"),
        ])
        #expect(result.rows.first?.supportCauses == [SupportCause(kind: .resource, path: snapshot)])
    }

    @Test("N7: test files under a directory link are inventoried under the link's path, and their edits seen")
    func directoryLink() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", CalcPackage.manifest)
        try fixture.write("Sources/Lib/Lib.swift", CalcPackage.library)
        try fixture.write("Shared/FooTests.swift", RoundTwoPackage.fooTests)
        try fixture.symlink("Tests/LibTests/Dir", to: "../../Shared")
        let base = try fixture.commit("base")
        try fixture.write("Shared/FooTests.swift", RoundTwoPackage.fooTests.replacingOccurrences(of: "==", with: "<="))
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        let linked = "Tests/LibTests/Dir/FooTests.swift"
        #expect(result.changedPaths.contains(
            ChangedPath(path: linked, change: .modified, pathClass: .test, module: "LibTests")
        ))
        let row = try #require(result.rows.first { $0.key.name == "testA()" })
        #expect(row.key.module == "LibTests")
        #expect(row.file == "Tests/LibTests/Dir/FooTests.swift")
        #expect(row.changeClass == .modifiedAssertive)
        #expect(!result.warnings.contains { $0.contains("symbolic link") })
    }

    @Test("D20: links to an enclosing directory are not followed, so no test row appears twice")
    func enclosingDirectoryLinks() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let target = #".testTarget(name: "FooTests", dependencies: ["Lib"])"#
        try fixture.write("Package.swift", RoundTwoPackage.staticManifest(target))
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1")
        try fixture.write("Tests/FooTests/FooTests.swift", RoundTwoPackage.fooTests)
        try fixture.symlink("Tests/FooTests/Self", to: ".")
        try fixture.symlink("Tests/FooTests/Up", to: "..")
        try fixture.symlink("Tests/FooTests/Root", to: "../..")
        let base = try fixture.commit("base")
        try fixture.write("Tests/FooTests/FooTests.swift", RoundTwoPackage.fooTests.replacingOccurrences(
            of: "==",
            with: "<="
        ))
        let head = try fixture.commit("head")

        let result = try Self.classify(fixture, base, head)
        #expect(result.rows.map(\.key.name) == ["testA()"])
        #expect(result.rows.first?.file == "Tests/FooTests/FooTests.swift")
        #expect(result.changedPaths.map(\.path) == ["Tests/FooTests/FooTests.swift"])
        #expect(!result.warnings.contains { $0.contains("could not be resolved") })
        let enclosing = result.warnings.filter { $0.contains("to an enclosing directory were not followed (D20)") }
        #expect(enclosing.count == 1)
        #expect(enclosing.first?.hasSuffix("Tests/FooTests/Root, Tests/FooTests/Self, Tests/FooTests/Up") == true)
    }

    @Test("N6: two non-UTF-8 paths that differ only in invalid bytes stay apart, so a change to one is listed")
    func undecodableCollision() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", CalcPackage.manifest)
        try fixture.commit("init")
        let first = Array("Tests/LibTests/fixture".utf8) + [0xFE] + Array(".json".utf8)
        let second = Array("Tests/LibTests/fixture".utf8) + [0xFF] + Array(".json".utf8)
        try fixture.stageRawPath(first, contents: "one")
        try fixture.stageRawPath(second, contents: "same")
        let base = try fixture.commitIndex("two byte-named files")
        try fixture.stageRawPath(first, contents: "two")
        let head = try fixture.commitIndex("edit one")

        let result = try Self.classify(fixture, base, head)
        #expect(result.changedPaths == [
            ChangedPath(path: #"Tests/LibTests/fixture\376.json"#, change: .modified, pathClass: .other, module: nil),
        ])
        #expect(result.warnings.contains(
            "2 path(s) not valid UTF-8, shown with octal escapes, classed other and not inventoried (D22): "
                + #"Tests/LibTests/fixture\376.json, Tests/LibTests/fixture\377.json"#
        ))
    }
}
