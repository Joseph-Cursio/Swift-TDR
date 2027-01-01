import TDReviewCore
@testable import TDReviewSwiftProfile

/// In-memory packages for the linkage tests (WL-1, CL-7): a manifest (or none), files, and the
/// hunks of one production file.
enum LinkageFixture {
    /// A static manifest: `Ledger` and `Other` are products, `TestKit` is test-support (SW-10).
    static let staticManifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(
            name: "Ledger",
            products: [
                .library(name: "Ledger", targets: ["Ledger"]),
                .library(name: "Other", targets: ["Other"]),
            ],
            targets: [
                .target(name: "Ledger"),
                .target(name: "Other"),
                .target(name: "TestKit", dependencies: ["Ledger"]),
                .testTarget(name: "LedgerTests", dependencies: ["TestKit"]),
                .testTarget(name: "OtherTests", dependencies: ["Other"]),
            ]
        )
        """

    /// A manifest that is not static, so the convention is used (D19).
    static let dynamicManifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(name: "Ledger", targets: makeTargets())
        """

    /// The package side `manifest` and `paths` describe.
    static func package(manifest: String?, paths: [String]) -> SwiftPackageSide {
        let all = paths + (manifest == nil ? [] : ["Package.swift"])
        return SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: all),
            manifest: manifest,
            manifestName: "Package.swift",
            paths: all
        )
    }

    /// One side of the linkage: `files` are split into test and test-support sources by the layout.
    static func side(_ revision: Revision, manifest: String?, files: [SourceFile]) -> SwiftLinkageSide {
        let package = package(manifest: manifest, paths: files.map(\.path))
        let tests = files.filter { package.layout.testModule(forSwiftFile: $0.path) != nil }
        let support = files.filter { package.layout.classify($0.path).pathClass == .testSupport }
        let snapshot = SwiftTestInventory.snapshot(of: tests, layout: package.layout)
        return SwiftLinkageSide(
            revision: revision,
            analysis: SwiftRevisionAnalysis.Side(snapshot: snapshot, sources: tests, package: package),
            supportFiles: support
        )
    }

    /// The hunks of one modified production file.
    static func hunks(path: String, base: String?, head: String?, module: String? = "Ledger") -> [ProductionHunk] {
        let change: ChangedPath.Change = base == nil ? .added : (head == nil ? .deleted : .modified)
        let changed = ChangedPath(path: path, change: change, pathClass: .production, module: nil)
        return SwiftProductionDiff.hunks(of: changed, base: base, head: head, module: module)
    }

    /// A Swift Testing key in suite `suite`.
    static func key(_ name: String, suite: String, module: String = "LedgerTests") -> TestKey {
        TestKey(module: module, suitePath: [suite], name: name)
    }
}
