import RevidCore
import RevidSwiftProfile
import Testing

@Suite("IN-6: Swift path classes by SwiftPM convention")
struct SwiftPathClassifierTests {
    @Test("Manifests at the package root", arguments: [
        "Package.swift",
        "Package@swift-6.0.swift",
        "Package@swift-5.9.2.swift",
        "Package.resolved",
        "./Package.swift",
    ])
    func manifest(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .manifest)
        #expect(classified.module == nil)
    }

    @Test("A Package.swift below the root is not the manifest", arguments: [
        ("Fixtures/Package.swift", PathClass.other),
        ("Sources/Lib/Package.swift", PathClass.production),
        ("Tests/LibTests/Fixtures/Package.swift", PathClass.test),
        ("Package@swift-6.0.txt", PathClass.other),
        ("Package.swift.orig", PathClass.other),
    ])
    func nestedManifestLookalike(path: String, expected: PathClass) {
        #expect(SwiftPathClassifier.classify(path).pathClass == expected)
    }

    @Test("Provider configuration", arguments: [
        ".swiftlint.yml",
        ".swiftlint/rules.yml",
        ".swiftlint/nested/more.yml",
        ".swiftprojectlint.yml",
        ".swift-format",
        ".swiftformat",
        ".revid.yml",
        "Sources/Lib/.swiftlint.yml",
        "Tests/LibTests/.swiftformat",
    ])
    func providerConfig(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .providerConfig)
        #expect(classified.module == nil)
    }

    @Test("Root-only provider files elsewhere are not provider config", arguments: [
        ("Docs/.revid.yml", PathClass.other),
        ("Sources/Lib/.swiftprojectlint.yml", PathClass.production),
        (".swiftlint", PathClass.other),
        ("Docs/.swiftlint/rules.yml", PathClass.other),
    ])
    func providerLookalike(path: String, expected: PathClass) {
        #expect(SwiftPathClassifier.classify(path).pathClass == expected)
    }

    @Test("Sources and Plugins are production, with no module", arguments: [
        "Sources/Lib/Lib.swift",
        "Sources/Lib/Nested/Deep/Helper.swift",
        "Sources/Lib/Resources/data.json",
        "Sources/README.md",
        "Plugins/Gen/Plugin.swift",
        "./Sources/Lib/Lib.swift",
    ])
    func production(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .production)
        #expect(classified.module == nil)
    }

    @Test("SwiftPM's other predefined source directories are production too (finding 19)", arguments: [
        "Source/Foo/F.swift",
        "src/Foo/F.swift",
        "srcs/Foo/Nested/F.swift",
        "./src/Foo/F.swift",
    ])
    func otherPredefinedSourceDirectories(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .production)
        #expect(classified.module == nil)
    }

    @Test("A bare Sources or Plugins entry, or another case, is not production", arguments: [
        "Sources", "Plugins", "sources/Lib/Lib.swift", "src", "SRC/Foo/F.swift",
    ])
    func bareProductionDirectory(path: String) {
        #expect(SwiftPathClassifier.classify(path).pathClass == .other)
    }

    @Test("Swift files under Tests/<Target>/ are tests of that module", arguments: [
        ("Tests/LibTests/LibTests.swift", "LibTests"),
        ("Tests/LibTests/Nested/Deeper/MoreTests.swift", "LibTests"),
        ("Tests/OtherTests/Helpers.swift", "OtherTests"),
        ("./Tests/LibTests/LibTests.swift", "LibTests"),
        ("Tests//LibTests/LibTests.swift", "LibTests"),
    ])
    func test(path: String, module: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .test)
        #expect(classified.module == module)
    }

    @Test("Other files under Tests/<Target>/ are resources or snapshots of that module (D10)", arguments: [
        ("Tests/LibTests/Fixtures/input.json", "LibTests"),
        ("Tests/LibTests/__Snapshots__/LibTests/renders.1.png", "LibTests"),
        ("Tests/LibTests/README.md", "LibTests"),
        ("Tests/UITests/Golden/output.txt", "UITests"),
        ("Tests/LibTests/Fixtures/Lib.swift.txt", "LibTests"),
    ])
    func resource(path: String, module: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .resourceOrSnapshot)
        #expect(classified.module == module)
    }

    @Test("A file directly in Tests/ is other", arguments: ["Tests/README.md", "Tests/LinuxMain.swift", "Tests"])
    func fileDirectlyInTests(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .other)
        #expect(classified.module == nil)
    }

    @Test("Everything else is other", arguments: [
        "README.md",
        "docs/guide.md",
        ".github/workflows/ci.yml",
        "Scripts/build.sh",
        "Examples/App/main.swift",
        "",
        ".gitignore",
    ])
    func other(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .other)
        #expect(classified.module == nil)
    }

    @Test("Never classes a path as test-support: SW-10 targets outside Tests/ are deferred")
    func noTestSupportYet() {
        let paths = ["Sources/TestSupport/Fixtures.swift", "Tests/LibTests/Support.swift", "TestSupport/A.swift"]
        #expect(paths.allSatisfy { SwiftPathClassifier.classify($0).pathClass != .testSupport })
    }
}
