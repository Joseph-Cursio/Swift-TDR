import TDReviewCore
@testable import TDReviewSwiftProfile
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
        ".td-review.yml",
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
        ("Docs/.td-review.yml", PathClass.other),
        ("Sources/Lib/.swiftprojectlint.yml", PathClass.other),
        (".swiftlint", PathClass.other),
        ("Docs/.swiftlint/rules.yml", PathClass.other),
    ])
    func providerLookalike(path: String, expected: PathClass) {
        #expect(SwiftPathClassifier.classify(path).pathClass == expected)
    }

    @Test("Sources and Plugins are production, with no module", arguments: [
        "Sources/Lib/Lib.swift",
        "Sources/Lib/Nested/Deep/Helper.swift",
        "Plugins/Gen/Plugin.swift",
        "./Sources/Lib/Lib.swift",
    ])
    func production(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .production)
        #expect(classified.module == nil)
    }

    @Test("E99: files SwiftPM builds by their path stay production under the convention", arguments: [
        "Sources/CSystem/shims.c",
        "Sources/CSystem/include/CSystem.h",
        "Sources/CSystem/include/module.modulemap",
        "Sources/CSystem/include/CSystem.apinotes",
        "Sources/Lib/asm.S",
        "Sources/Lib/asm.s",
        "Sources/Lib/Bridge.mm",
        "Sources/Lib/Bridge.m",
        "Sources/Lib/x.cpp",
        "Sources/Lib/x.cc",
        "Sources/Lib/x.cxx",
        "Sources/Lib/include/x.hpp",
        "Sources/Lib/include/x.hh",
        "Sources/Lib/include/x.h++",
        "Sources/Lib/include/x.hp",
        "Sources/Lib/include/x.hxx",
        "Sources/Lib/include/x.H",
        "Sources/Lib/include/x.ipp",
        "Sources/Lib/include/x.def",
        "Sources/Lib/Media.xcassets/AppIcon.appiconset/Contents.json",
        "Sources/Lib/Media.xcassets/.x/Contents.json",
        "Sources/Lib/Model.xcdatamodeld/.keep",
        "Sources/Lib/en.lproj/Localizable.strings",
        "Sources/Lib/Model.xcdatamodeld/Model.xcdatamodel/contents",
        "Sources/Lib/Mapping.xcmappingmodel/xcmapping.xml",
        "Sources/Lib/PrivacyInfo.xcprivacy",
        "Sources/Lib/Shaders.metal",
        "Sources/Lib/Main.storyboard",
        "Sources/Lib/View.xib",
        "Sources/Lib/View.nib",
        "Sources/Lib/Localizable.xcstrings",
        "Sources/Lib/Package.swift",
        "Sources/main.swift",
        "Plugins/Gen/Plugin.swift",
    ])
    func builtByPath(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .production)
        #expect(classified.module == nil)
    }

    @Test("E99: TD-Review also builds C-family textual includes, which SwiftPM calls unhandled", arguments: [
        "Sources/CCrypto/crypto/fipsmodule/bn.c.inc",
        "Sources/CCrypto/crypto/table.cc.inc",
        "Sources/CxxLib/include/Vector.inl",
        "Sources/CxxLib/include/Vector.tcc",
        "Sources/CxxLib/include/Vector.tpp",
    ])
    func textualIncludes(path: String) {
        #expect(SwiftPathClassifier.classify(path).pathClass == .production)
    }

    @Test("E99: files SwiftPM would not build read other under the convention", arguments: [
        "Sources/System/CMakeLists.txt",
        "Sources/CMakeLists.txt",
        "Sources/README.md",
        "Sources/.gitkeep",
        "Sources/Lib/Resources/data.json",
        "Sources/Lib/Lib.docc/Lib.md",
        "Sources/Lib/Lib.docc/Resources/image.png",
        "Sources/Lib/Lib.docc/Resources/Tutorial.swift",
        "Sources/Lib/.gitkeep",
        "Sources/Lib/.hidden/A.swift",
        "Sources/.Hidden/A.swift",
        "Sources/Lib/Foo.swift.gyb",
        "Sources/Lib/Demo.playground/Contents.swift",
        "Sources/Lib/App.xcodeproj/project.pbxproj",
        "Sources/Lib/App.xcworkspace/contents.xcworkspacedata",
        "Sources/Lib.docc/Lib.md",
        "Sources/Lib/Info.plist",
        "Sources/Lib/X.SWIFT",
        "Sources/Lib/x.C",
        "Sources/Lib/Makefile",
        "Plugins/Gen/README.md",
        "src/Foo/notes.txt",
    ])
    func notBuiltByPath(path: String) {
        let classified = SwiftPathClassifier.classify(path)
        #expect(classified.pathClass == .other)
        #expect(classified.module == nil)
    }

    @Test("E99: the target directory itself is never an opaque resource, as in SwiftPM")
    func targetRootNotOpaque() {
        // A target named like a resource directory: its files go through the file rules.
        #expect(SwiftPathClassifier.classify("Sources/Lib.xcassets/Lib.swift").pathClass == .production)
        #expect(SwiftPathClassifier.classify("Sources/Lib.xcassets/notes.txt").pathClass == .other)
        // Below the target directory, the same name is an opaque resource.
        #expect(SwiftPathClassifier.classify("Sources/Lib/Art.xcassets/notes.txt").pathClass == .production)
    }

    @Test("E99: the file-rule table is pinned, so a SwiftPM drift is a deliberate edit")
    func pinnedTable() {
        #expect(SwiftPMFileRules.sourceExtensions == ["swift", "c", "m", "mm", "cc", "cpp", "cxx", "s", "S"])
        #expect(SwiftPMFileRules.headerExtensions == [
            "h", "hh", "hpp", "h++", "hp", "hxx", "H", "ipp", "def", "modulemap", "apinotes",
        ])
        #expect(SwiftPMFileRules.resourceExtensions == [
            "nib", "xib", "storyboard", "xcassets", "xcstrings", "xcdatamodeld", "xcdatamodel", "xcmappingmodel",
            "metal", "xcprivacy",
        ])
        #expect(SwiftPMFileRules.textualIncludeExtensions == ["inc", "inl", "tcc", "tpp"])
        #expect(SwiftPMFileRules.ignoredExtensions == ["xcodeproj", "playground", "xcworkspace", "docc"])
        #expect(SwiftPMFileRules.localizationExtension == "lproj")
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
