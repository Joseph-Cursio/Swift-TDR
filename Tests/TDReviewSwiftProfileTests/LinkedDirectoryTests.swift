import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D20: a directory a target reaches by several paths is compiled once, so its Swift files are listed once.
@Suite("Directory links inside a target: each Swift file is listed once, under a stable name (D20)")
struct LinkedDirectoryTests {
    static let staticManifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(name: "P", products: [.library(name: "L", targets: ["L"])], targets: [
            .target(name: "L"),
            .testTarget(name: "T", dependencies: ["L"]),
            .testTarget(name: "U", dependencies: ["L"]),
        ])
        """

    /// Not static, so the layout is the convention's (D19, D25).
    static let dynamicManifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let names = ["T", "U"]
        let package = Package(name: "P", targets: [.target(name: "L")] + names.map { .testTarget(name: $0) })
        """

    static func suite(_ name: String, limit: Int = 2) -> String {
        """
        import Testing
        @Suite struct \(name) {
            @Test func \(name.lowercased())() { #expect(helper() < \(limit)) }
        }
        """
    }

    static func helper(_ value: Int) -> String { "func helper() -> Int { \(value) }\n" }

    /// `Tests/T/Sub` holds a suite and a helper; `links` are links to it beside it.
    static func package(
        _ links: [String], manifest: String = staticManifest, prefix: String = ""
    ) throws -> PackageRepositoryFixture {
        let fixture = try PackageRepositoryFixture()
        try fixture.write(prefix + "Package.swift", manifest)
        try fixture.write(prefix + "Sources/L/L.swift", "public let one = 1\n")
        try fixture.write(prefix + "Tests/T/Sub/A.swift", suite("Alpha"))
        try fixture.write(prefix + "Tests/T/Sub/H.swift", helper(1))
        for link in links {
            try fixture.symlink(prefix + "Tests/T/\(link)", to: "Sub")
        }
        return fixture
    }

    static func analyze(
        _ fixture: PackageRepositoryFixture, _ base: String, _ head: String, prefix: String = ""
    ) throws -> SwiftRevisionAnalysis {
        try SwiftClassification.analyze(
            repository: fixture.repository, base: base, head: head, packagePrefix: prefix
        )
    }

    /// Every row's file and class, in order.
    static func rows(_ analysis: SwiftRevisionAnalysis) -> [String] {
        analysis.result.rows.map { "\($0.file) \($0.key.name) \($0.changeClass.rawValue)" }.sorted()
    }

    static let unchanged = ChangeClass.unchanged.rawValue

    @Test("A linked directory's files are listed once, by their real path, whatever the links are called", arguments: [
        (staticManifest, ""), (staticManifest, "Pkg/"), (dynamicManifest, ""), (dynamicManifest, "Pkg/"),
    ])
    func realPathNames(manifest: String, prefix: String) throws {
        let fixture = try Self.package(["ALink", "ZLink"], manifest: manifest, prefix: prefix)
        defer { fixture.remove() }
        let base = try fixture.commit("base")
        try fixture.write(prefix + "Tests/T/Sub/H.swift", Self.helper(0))
        let head = try fixture.commit("head")
        let analysis = try Self.analyze(fixture, base, head, prefix: prefix)
        #expect(Self.rows(analysis) == ["Tests/T/Sub/A.swift alpha() \(ChangeClass.supportAffected.rawValue)"])
        #expect(analysis.result.rows.first?.supportCauses == [
            SupportCause(kind: .helper, path: "Tests/T/Sub/H.swift"),
        ])
        #expect(analysis.result.changedPaths.map(\.path) == ["Tests/T/Sub/H.swift"])
        #expect(analysis.head.snapshot.supportItems.map(\.file) == ["Tests/T/Sub/H.swift"])
        #expect(analysis.head.snapshot.entries.allSatisfy { $0.key.tieBreakerFile == nil })
    }

    @Test("A directory the target excludes is a source only through its link, and is named by it")
    func excludedRealPath() throws {
        let manifest = Self.staticManifest.replacingOccurrences(
            of: #"name: "T", dependencies: ["L"]"#, with: #"name: "T", dependencies: ["L"], exclude: ["Sub"]"#
        )
        let fixture = try Self.package(["Link"], manifest: manifest)
        defer { fixture.remove() }
        let base = try fixture.commit("base")
        try fixture.write("Tests/T/Sub/A.swift", Self.suite("Alpha", limit: 3))
        let head = try fixture.commit("head")
        let analysis = try Self.analyze(fixture, base, head)
        #expect(analysis.result.rows.map(\.file) == ["Tests/T/Link/A.swift"])
        // The excluded path changed too, and a test can read it.
        #expect(analysis.result.changedPaths.map(\.path) == ["Tests/T/Link/A.swift", "Tests/T/Sub/A.swift"])
    }

    @Test("Two targets that reach one directory each compile it, and a link to a file is a file of its own")
    func separateCopies() throws {
        let fixture = try Self.package([])
        defer { fixture.remove() }
        try fixture.symlink("Tests/U/Link", to: "../T/Sub")
        try fixture.symlink("Tests/T/Z.swift", to: "Sub/A.swift")
        let base = try fixture.commit("base")
        let analysis = try Self.analyze(fixture, base, base)
        #expect(analysis.result.rows.map(\.file).sorted() == [
            "Tests/T/Sub/A.swift", "Tests/T/Z.swift", "Tests/U/Link/A.swift",
        ])
        #expect(!analysis.result.disclosures.contains(LinkedFileNames.disclosure))
    }

    @Test("Links that lead outside the target, into each other, or through each other list each file once")
    func otherShapes() throws {
        let fixture = try Self.package([])
        defer { fixture.remove() }
        try fixture.write("Shared/B.swift", Self.suite("Beta"))
        try fixture.write("Shared/In/C.swift", Self.suite("Gamma"))
        try fixture.symlink("Tests/T/K", to: "../../Shared")
        try fixture.symlink("Tests/T/J", to: "../../Shared/In")
        try fixture.symlink("Tests/T/I", to: "K")
        try fixture.write("Tests/U/A/D.swift", Self.suite("Delta"))
        try fixture.write("Tests/U/B/E.swift", Self.suite("Epsilon"))
        try fixture.symlink("Tests/U/A/toB", to: "../B")
        try fixture.symlink("Tests/U/B/toA", to: "../A")
        let base = try fixture.commit("base")
        #expect(Self.rows(try Self.analyze(fixture, base, base)) == [
            "Tests/T/I/B.swift beta() \(Self.unchanged)",
            "Tests/T/I/In/C.swift gamma() \(Self.unchanged)",
            "Tests/T/Sub/A.swift alpha() \(Self.unchanged)",
            "Tests/U/A/D.swift delta() \(Self.unchanged)",
            "Tests/U/B/E.swift epsilon() \(Self.unchanged)",
        ])
    }

    @Test("Adding or removing a link, or moving the directory behind one, changes no test and lists no path")
    func linkOnlyCommits() throws {
        let fixture = try Self.package([])
        defer { fixture.remove() }
        try fixture.write("Shared/B.swift", Self.suite("Beta"))
        try fixture.symlink("Tests/T/Link", to: "../../Shared")
        let base = try fixture.commit("base")
        // `ALink` sorts before `Link`, but only `Link` is there at both revisions.
        try fixture.symlink("Tests/T/ALink", to: "../../Shared")
        try fixture.symlink("Tests/T/Again", to: "Sub")
        let linked = try fixture.commit("links")
        try fixture.git("mv", "Tests/T/Sub", "Tests/T/New")
        try fixture.delete("Tests/T/Again")
        try fixture.symlink("Tests/T/Sub", to: "New")
        let moved = try fixture.commit("moved behind a link")
        for (from, to, link) in [
            (base, linked, "Link"), (linked, base, "Link"), (base, moved, "Link"),
            (linked, moved, "ALink"), (moved, linked, "ALink"),
        ] {
            let analysis = try Self.analyze(fixture, from, to)
            #expect(Self.rows(analysis) == [
                "Tests/T/\(link)/B.swift beta() \(Self.unchanged)", "Tests/T/Sub/A.swift alpha() \(Self.unchanged)",
            ])
            #expect(analysis.result.changedPaths.isEmpty)
        }
        let added = try Self.analyze(fixture, base, linked)
        #expect(added.result.disclosures.contains("head: " + LinkedFileNames.disclosure))
        // IN-2: the tree on disk differs, so the key does too.
        #expect(added.base.partitions != added.head.partitions)
    }

    @Test("Production files and files that are not Swift keep every path")
    func otherFilesKeepTheirPaths() throws {
        let fixture = try Self.package(["Link"])
        defer { fixture.remove() }
        try fixture.write("Tests/T/Sub/data.json", "1")
        try fixture.write("Sources/L/In/P.swift", "let two = 2\n")
        try fixture.symlink("Sources/L/Also", to: "In")
        let base = try fixture.commit("base")
        try fixture.write("Tests/T/Sub/data.json", "2")
        try fixture.write("Sources/L/In/P.swift", "let two = 3\n")
        let head = try fixture.commit("head")
        #expect(try Self.analyze(fixture, base, head).result.changedPaths.map(\.path) == [
            "Sources/L/Also/P.swift", "Sources/L/In/P.swift", "Tests/T/Link/data.json", "Tests/T/Sub/data.json",
        ])
    }

    @Test("Any path the runner or the compiler reports for a linked file reads as its name")
    func reportedPaths() throws {
        let fixture = try Self.package(["Link"])
        defer { fixture.remove() }
        let base = try fixture.commit("base")
        let side = try Self.analyze(fixture, base, base).head
        let key = try #require(side.snapshot.entries.first?.key)
        let locator = side.locator
        for path in ["Tests/T/Link/A.swift", "Tests/T/Sub/A.swift", "T/A.swift"] {
            #expect(locator.resolved(file: path, test: key) == "Tests/T/Sub/A.swift")
            #expect(locator.site(of: IssueLocation(path: path, line: 3), test: key, file: path) == .assertion)
        }
        let log = "/w/Tests/T/Link/A.swift:3:5: error: no\n/w/Tests/U/Link/A.swift:3:5: error: no\n"
        let paths = PackagePaths(root: "/w", linkedNames: side.package.linkedNames)
        #expect(SwiftBuildLogParser.read(log, paths: paths).errors.map(\.path) == [
            "Tests/T/Sub/A.swift", "Tests/U/Link/A.swift",
        ])
    }
}
