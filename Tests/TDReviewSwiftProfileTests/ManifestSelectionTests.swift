@testable import TDReviewSwiftProfile
import Testing

/// D19, E84: which root manifest SwiftPM 6.4 reads (`ManifestLoader.findManifest`), and how a
/// `swift-tools-version` specification is read (`ToolsVersionParser`).
@Suite("E84: manifest selection and tools-version specifications, as SwiftPM reads them")
struct ManifestSelectionTests {
    private static func specification(_ version: String?) -> String {
        (version.map { "// swift-tools-version:\($0)\n" } ?? "") + "import PackageDescription\n"
    }

    @Test("N5: SwiftPM's candidate for Swift 6.4: the highest Package@swift-<v>.swift, v <= 6.4, else Package.swift",
          arguments: [
              (["Package.swift"], "Package.swift"),
              (["Package.swift", "Package@swift-5.9.swift", "Package@swift-6.0.swift"], "Package@swift-6.0.swift"),
              (["Package.swift", "Package@swift-6.4.1.swift", "Package@swift-7.swift"], "Package.swift"),
              (["Package.swift", "Package@swift-6.3.swift", "Package@swift-6.10.swift"], "Package@swift-6.3.swift"),
              (["Package.swift", "Package@swift-x.swift", "Package@swift-.swift"], "Package.swift"),
              (["Package@swift-6.0.swift"], nil),
          ])
    func selection(files: [String], expected: String?) {
        // Every version-specific manifest declares 6.0, above Package.swift's 5.0 (E84).
        let paths = files + ["Sources/Lib/Package@swift-5.swift"]
        let picked = ManifestSelection.manifestName(among: paths) {
            Self.specification($0 == "Package.swift" ? "5.0" : "6.0")
        }
        #expect(picked == expected)
    }

    @Test("E84: an exact key (6.4.0, then 6.4, then 6) is read without comparing tools versions",
          arguments: [
              (["Package.swift", "Package@swift-6.swift", "Package@swift-6.4.0.swift"], "Package@swift-6.4.0.swift"),
              (["Package.swift", "Package@swift-6.swift", "Package@swift-6.4.swift"], "Package@swift-6.4.swift"),
              // Package@swift-6.3.swift ranks higher, but @swift-6 is an exact key.
              (["Package.swift", "Package@swift-6.swift", "Package@swift-6.3.swift"], "Package@swift-6.swift"),
              // A newer Package.swift (6.2 against the exact key's 6.0) does not win either.
              (["Package.swift", "Package@swift-6.swift"], "Package@swift-6.swift"),
          ])
    func exactKey(files: [String], expected: String) {
        let paths = files + ["Sources/Lib/Lib.swift"]
        let picked = ManifestSelection.manifestName(among: paths) {
            Self.specification($0 == "Package.swift" ? "6.2" : "6.0")
        }
        #expect(picked == expected)
        #expect(ManifestSelection.manifestsToRead(among: paths) == [expected])
    }

    @Test("E84: the candidate is read when its tools version is above Package.swift's or that one is unsupported",
          arguments: [
              // swift-async-algorithms: Package.swift 6.2 beside Package@swift-5.8.swift.
              ("6.2", "5.8", "Package@swift-5.8.swift", "Package.swift"),
              // swift-case-paths #216: Package.swift 5.9 beside Package@swift-6.0.swift.
              ("5.9", "6.0", "Package@swift-6.0.swift", "Package@swift-6.0.swift"),
              // Equal tools versions read Package.swift.
              ("6.0", "6.0", "Package@swift-6.0.swift", "Package.swift"),
              ("5.9", "5.9", "Package@swift-5.9.swift", "Package.swift"),
              // A Package.swift newer than the toolchain is unsupported: the candidate stays.
              ("6.5", "6.0", "Package@swift-6.0.swift", "Package@swift-6.0.swift"),
              // A malformed specification stops SwiftPM; TD-Review keeps the candidate.
              ("x", "5.9", "Package@swift-5.9.swift", "Package@swift-5.9.swift"),
              ("5.9", "x", "Package@swift-5.8.swift", "Package@swift-5.8.swift"),
              // A candidate named below 4.0 counts as 3.1, whatever it declares.
              ("4.0", "9.9", "Package@swift-3.swift", "Package.swift"),
          ])
    func comparesToolsVersions(regular: String, declared: String, candidate: String, expected: String) {
        let texts = ["Package.swift": Self.specification(regular), candidate: Self.specification(declared)]
        let paths = ["Package.swift", candidate, "Sources/Lib/Lib.swift"]
        #expect(ManifestSelection.manifestName(among: paths) { texts[$0] } == expected)
        #expect(ManifestSelection.manifestsToRead(among: paths) == ["Package.swift", candidate])
    }

    @Test("E84: a Package.swift with no specification counts as 3.1, which is unsupported",
          arguments: [("5.0", "Package@swift-5.0.swift"), (nil, "Package@swift-3.swift")] as [(String?, String)])
    func unmarkedPackageSwift(declared: String?, candidate: String) {
        let texts = ["Package.swift": Self.specification(nil), candidate: Self.specification(declared)]
        #expect(ManifestSelection.manifestName(among: ["Package.swift", candidate]) { texts[$0] } == candidate)
    }

    @Test("E84: Package.swift's specification is found where SwiftPM finds it", arguments: [
        "\n\n// swift-tools-version: 6.1\nimport PackageDescription\n",
        "  // swift-tools-version: 6.1\nimport PackageDescription\n",
        "// Swift-Tools-Version: 6.1\nimport PackageDescription\n",
        "// Copyright 2026 Example\n// Licensed under Apache 2.0\n\n// swift-tools-version: 6.1\nimport Foundation\n",
        "/*\n Copyright 2026\n*/\n// swift-tools-version:6.1\nimport PackageDescription\n",
    ])
    func regularSpecificationPlacement(regular: String) {
        let texts = ["Package.swift": regular, "Package@swift-5.10.swift": Self.specification("5.10")]
        let paths = ["Package.swift", "Package@swift-5.10.swift"]
        #expect(ManifestSelection.manifestName(among: paths) { texts[$0] } == "Package.swift")
    }

    @Test("E84: tools-version specifications", arguments: [
        ("// swift-tools-version:5.8\n", .version([5, 8, 0])),
        ("// swift-tools-version: 6.2.3\r\nimport PackageDescription", .version([6, 2, 3])),
        ("// swift-tools-version:6.0; (swiftLanguageVersions)\n", .version([6, 0, 0])),
        ("//swift-tools-version:5.8.0-dev.al+sha.x\n", .version([5, 8, 0])),
        ("\t// SWIFT-TOOLS-VERSION:\t6.0\n", .version([6, 0, 0])),
        ("\n// swift-tools-version:5.3\n", .version([5, 3, 0])),
        ("// header\n// swift-tools-version:6.0\n", .version([6, 0, 0])),
        ("import PackageDescription\n", .unmarked),
        ("\n\n", .unmarked),
        ("", .malformed),
        ("// swift-tools-version: six\n", .malformed),
        ("// swift-tools-version:6\n", .malformed),
        ("// swift-tools-version:6.0 \n", .malformed),
        ("// swift-tools-version:6.0.1.2\n", .malformed),
        ("/// swift-tools-version:6.0\n", .malformed),
        ("// swift-tools:6.0\n", .malformed),
        // Below 5.4: one space after `//`, none after the label, only line feeds before it.
        ("// swift-tools-version: 5.3\n", .malformed),
        ("//swift-tools-version:5.3\n", .malformed),
        (" // swift-tools-version:5.3\n", .malformed),
        // Below 6.0 only on the first line.
        ("// header\n// swift-tools-version:5.9\n", .malformed),
    ] as [(String, ManifestToolsVersion)])
    func specification(text: String, expected: ManifestToolsVersion) {
        #expect(ManifestToolsVersion(manifest: text) == expected)
    }
}
