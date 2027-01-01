import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E129 from two commits: which changed production files keep their code, and whether the pull request is test-only.
@Suite("E129: production files that keep their code, from two commits")
struct SameCodeFilesTests {
    private static let library = "Sources/Lib/Lib.swift"
    private static let manifest = """
        // swift-tools-version:6.0
        import PackageDescription
        let package = Package(name: "P", targets: [
            .target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"]),
        ])
        """
    private static let source = "/// One.\npublic let one = 1\n"

    /// A package whose head changes one test and writes `files`; `nil` deletes one.
    private static func judge(
        head: [String: String?], base: [String: String] = [:], manifest: String = manifest, changesTest: Bool = true
    ) throws -> (linkage: LinkageReport, diff: ProductionDiff) {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", manifest)
        try fixture.write(library, source)
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func one() {}\n")
        for (path, text) in base {
            try fixture.write(path, text)
        }
        let old = try fixture.commit("base")
        if changesTest {
            try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test(.disabled()) func one() {}\n")
        }
        for (path, text) in head {
            if let text {
                try fixture.write(path, text)
            } else {
                try fixture.delete(path)
            }
        }
        return try judge(fixture, base: old)
    }

    /// Commits `fixture`'s files and compares them with `base`.
    private static func judge(
        _ fixture: PackageRepositoryFixture, base: String
    ) throws -> (linkage: LinkageReport, diff: ProductionDiff) {
        let head = try fixture.commit("head")
        let analysis = try SwiftClassification.analyze(
            repository: fixture.repository, base: base, head: head, packagePrefix: ""
        )
        let linkage = try SwiftLinkage.build(SwiftLinkageInput(
            repository: fixture.repository, base: base, head: head, packagePrefix: "", analysis: analysis
        ))
        return (linkage, ProductionDiff(analysis.result.changedPaths, sameCode: Set(linkage.sameCodeFiles)))
    }

    @Test("A changed comment keeps the code, so the pull request is test-only, and its hunk is still listed")
    func comment() throws {
        let judged = try Self.judge(head: [Self.library: "/// The number one.\npublic let one = 1\n"])
        #expect(judged.linkage.sameCodeFiles == [Self.library])
        #expect(judged.linkage.hunks.map(\.path) == [Self.library])
        #expect(judged.diff.testOnly)
        #expect(judged.diff.sameCodeFiles == 1)
    }

    @Test("An edit with no line in it: the last line break, or a byte order mark", arguments: [
        "/// One.\npublic let one = 1", "\u{FEFF}/// One.\npublic let one = 1\n",
    ])
    func noHunk(_ head: String) throws {
        let judged = try Self.judge(head: [Self.library: head])
        #expect(judged.linkage.sameCodeFiles == [Self.library])
        #expect(judged.diff.testOnly)
    }

    @Test("A pull request that changes a comment and no test isn't test-only")
    func noTest() throws {
        let judged = try Self.judge(head: [Self.library: "public let one = 1\n"], changesTest: false)
        #expect(judged.diff.sameCodeFiles == 1)
        #expect(!judged.diff.testOnly)
    }

    @Test("A Swift file that a target ships as a resource counts whole")
    func resource() throws {
        let path = "Sources/Lib/Templates/Main.swift"
        let judged = try Self.judge(
            head: [path: "// b\n"], base: [path: "// a\n"],
            manifest: Self.manifest.replacingOccurrences(
                of: ".target(name: \"Lib\")", with: ".target(name: \"Lib\", resources: [.copy(\"Templates\")])"
            )
        )
        #expect(judged.linkage.sameCodeFiles.isEmpty)
        #expect(!judged.diff.testOnly)
    }

    @Test("A file that stops being UTF-8 counts as changed")
    func encoding() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let accented = "// \u{E9}\npublic let one = 1\n"
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func one() {}\n")
        try fixture.write(Self.library, accented)
        let base = try fixture.commit("base")
        let latin = try #require(accented.data(using: .isoLatin1))
        try latin.write(to: fixture.root.appendingPathComponent(Self.library))
        #expect(try Self.judge(fixture, base: base).linkage.sameCodeFiles.isEmpty)
    }

    @Test("One file with changed code is enough for a production change")
    func oneOfTwo() throws {
        let other = "Sources/Lib/Other.swift"
        let judged = try Self.judge(
            head: [other: "public let two = 3\n", Self.library: "public let one = 1\n"],
            base: [other: "public let two = 2\n"]
        )
        #expect(judged.linkage.sameCodeFiles == [Self.library])
        #expect(!judged.diff.testOnly)
    }

    @Test("A README at the package root isn't counted (E131)")
    func readme() throws {
        let judged = try Self.judge(head: ["README.md": "Words.\n"])
        #expect(judged.diff.testOnly)
        #expect(judged.diff.documents == ["README"])
    }

    /// Each changes one thing beside the test.
    private static let otherHeads: [[String: String?]] = [
        ["Sources/Lib/New.swift": "// Nothing yet.\n"],
        ["Sources/Lib/Old.swift": nil],
        ["Sources/CLib/lib.c": "/* two */ int one;\n"],
        ["Package.swift": manifest + "\n// A comment.\n"],
        ["docs/rules.md": "Words.\n"],
    ]

    @Test("Other files may change the code: added, deleted, not Swift, the manifest, a document", arguments: otherHeads)
    func others(_ head: [String: String?]) throws {
        let base = ["Sources/Lib/Old.swift": "// Nothing.\n", "Sources/CLib/lib.c": "/* one */ int one;\n"]
        let judged = try Self.judge(head: head, base: base)
        #expect(judged.linkage.sameCodeFiles.isEmpty)
        #expect(!judged.diff.testOnly)
    }
}
